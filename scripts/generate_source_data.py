"""
Synthetic source-data generator for the HR Data Mart project.

The original course database (ISE 558, Spring 2026, shared via Snowflake as
CONSULTING_DB_INITIAL / CONSULTING_DB_UPDATE) is not redistributable. This script
rebuilds the six source tables the HR mart reads, matching the original:

  * table and column names, and column types (dates stored as TEXT, CONSULTANTID
    as TEXT, BUSINESSUNITID as NUMBER, YEARMONTH as NUMBER)
  * row counts of the baseline load
      CONSULTANT 108 | CONSULTANTTITLEHISTORY 112 (108 Hire + 4 Layoff)
      TITLE 6 | BUSINESSUNIT 4 | NON_BILLABLE_HOURS 658 | PAYROLL 638
  * value domains (6 titles T1-T6, 4 business units, EVENT_TYPE values)
  * data window of the baseline: 2024-01 .. 2024-06

The VALUES (salaries, hours, names, who gets laid off) are synthetic.

Two batches are written:
  data/baseline/  -> mirrors CONSULTING_DB_INITIAL (Jan-Jun 2024)
  data/update/    -> incremental batch, Jul-Dec 2024: new hours and payroll,
                     promotions, new hires and layoffs. Rows are NEW rows only
                     (append to the baseline tables).

Designed-in behaviour (documented so nobody mistakes it for a finding):
  * utilization depends on title (juniors billable-heavy, VPs low) plus a
    persistent per-consultant effect and month-to-month noise
  * promotion probability rises mildly with H1 utilization and title tenure
  * a few consultants are deliberately under-utilized (<50%) or over 100%
  * ~20 consultant-months have their hours split across two entries
    (timesheet corrections), so the source is not unique per consultant-month
  * two update-batch hires and two promotions start mid-month (edge cases for
    "effective title as of month start" logic)

Usage:  python scripts/generate_source_data.py   (deterministic, seed 558)
"""

from __future__ import annotations

import calendar
from datetime import date, datetime, timedelta
from pathlib import Path

import numpy as np
import pandas as pd

SEED = 558
ROOT = Path(__file__).resolve().parents[1]
OUT_BASE = ROOT / "data" / "baseline"
OUT_UPD = ROOT / "data" / "update"

STD_HOURS = 160  # 20 working days x 8h, the original mart's assumption

TITLES = [
    ("T1", "Junior Consultant"),
    ("T2", "Consultant"),
    ("T3", "Senior Consultant"),
    ("T4", "Lead Consultant"),
    ("T5", "Project Manager"),
    ("T6", "Vice President"),
]
BUSINESS_UNITS = [
    (1, "North America"),
    (2, "Central and South America"),
    (3, "EMEA"),
    (4, "Asia Pacific"),
]

# headcount pyramid for the 108 baseline consultants
TITLE_MIX = {"T1": 24, "T2": 30, "T3": 24, "T4": 15, "T5": 10, "T6": 5}
BU_WEIGHTS = [0.42, 0.18, 0.23, 0.17]

# annual salary bands (USD)
SALARY_BAND = {
    "T1": (68_000, 84_000),
    "T2": (84_000, 104_000),
    "T3": (104_000, 128_000),
    "T4": (128_000, 152_000),
    "T5": (148_000, 180_000),
    "T6": (205_000, 260_000),
}
# mean billable share of the 160h standard month, by title
BILLABLE_MEAN = {"T1": 0.82, "T2": 0.80, "T3": 0.76, "T4": 0.70, "T5": 0.58, "T6": 0.35}
# years of service range at 2024 by title (for HIRE_YEAR)
TENURE_RANGE = {"T1": (0, 2), "T2": (1, 4), "T3": (3, 7), "T4": (5, 10), "T5": (7, 13), "T6": (10, 18)}

FIRST = (
    "James Mary Robert Patricia John Jennifer Michael Linda David Elizabeth William "
    "Barbara Richard Susan Joseph Jessica Thomas Sarah Charles Karen Daniel Lisa "
    "Matthew Nancy Anthony Betty Mark Sandra Steven Ashley Andrew Emily Joshua Michelle "
    "Kevin Amanda Brian Melissa Wei Mei Arjun Priya Carlos Sofia Mateo Valentina Kenji "
    "Yuki Ahmed Fatima Lukas Emma Noah Olivia Liam Chloe Ethan Grace Hiro Ana Diego Lucia"
).split()
LAST = (
    "Smith Johnson Williams Brown Jones Garcia Miller Davis Rodriguez Martinez Hernandez "
    "Lopez Gonzalez Wilson Anderson Thomas Taylor Moore Jackson Martin Lee Perez Thompson "
    "White Harris Sanchez Clark Ramirez Lewis Robinson Walker Young Allen King Wright Scott "
    "Nguyen Chen Wang Zhang Liu Patel Shah Kim Park Tanaka Sato Muller Schmidt Rossi "
    "Silva Santos Oliveira Costa Dubois Laurent Novak Ivanov Kowalski Okafor Mensah"
).split()

BASE_MONTHS = [date(2024, m, 1) for m in range(1, 7)]
UPD_MONTHS = [date(2024, m, 1) for m in range(7, 13)]


def last_day(d: date) -> date:
    return date(d.year, d.month, calendar.monthrange(d.year, d.month)[1])


def last_business_day(d: date) -> date:
    x = last_day(d)
    while x.weekday() >= 5:
        x -= timedelta(days=1)
    return x


def ts(d: date, rng) -> str:
    """LAST_UPDATE-style text timestamp."""
    t = datetime(d.year, d.month, d.day, int(rng.integers(8, 19)), int(rng.integers(0, 60)), int(rng.integers(0, 60)))
    return t.strftime("%Y-%m-%d %H:%M:%S")


def round_salary(x: float) -> int:
    return int(round(x / 500.0) * 500)


class Gen:
    def __init__(self) -> None:
        self.rng = np.random.default_rng(SEED)
        self.consultants: list[dict] = []
        self.history: list[dict] = []
        self.hours: list[dict] = []
        self.payroll: list[dict] = []
        self.next_cid = 1
        self.next_hist_id = 1
        self.next_pay_id = 1
        self.used_names: set[tuple[str, str]] = set()
        # state per consultant id
        self.title: dict[str, str] = {}
        self.salary: dict[str, int] = {}
        self.hire: dict[str, date] = {}
        self.term: dict[str, date | None] = {}
        self.effect: dict[str, float] = {}  # persistent utilization effect
        self.title_since: dict[str, date] = {}

    # ---------- entities ----------
    def new_name(self) -> tuple[str, str]:
        while True:
            f = str(self.rng.choice(FIRST))
            l = str(self.rng.choice(LAST))
            if (f, l) not in self.used_names:
                self.used_names.add((f, l))
                return f, l

    def add_consultant(self, title: str, hire_dt: date, hire_year: int, batch: str) -> str:
        cid = f"C{self.next_cid:04d}"
        self.next_cid += 1
        f, l = self.new_name()
        bu = int(self.rng.choice([1, 2, 3, 4], p=BU_WEIGHTS))
        self.consultants.append(
            {
                "CONSULTANTID": cid,
                "BUSINESSUNITID": bu,
                "FIRST_NAME": f,
                "LAST_NAME": l,
                "EMAIL": f"{f.lower()}.{l.lower()}@consultingfirm.example",
                "CONTACT": f"({self.rng.integers(201, 990)}) {self.rng.integers(200, 999)}-{self.rng.integers(1000, 9999)}",
                "HIRE_YEAR": hire_year,
                "LAST_UPDATE": ts(hire_dt, self.rng),
                "_batch": batch,
            }
        )
        lo, hi = SALARY_BAND[title]
        sal = round_salary(self.rng.uniform(lo, hi))
        self.title[cid] = title
        self.salary[cid] = sal
        self.hire[cid] = hire_dt
        self.term[cid] = None
        self.title_since[cid] = date(hire_year, 1, 1)
        eff = self.rng.normal(0, 0.07)
        self.effect[cid] = float(eff)
        self.add_event(cid, title, hire_dt, "Hire", sal, batch)
        return cid

    def add_event(self, cid: str, title: str, start: date, event: str, salary: int, batch: str) -> None:
        self.history.append(
            {
                "RECORDID": self.next_hist_id,
                "CONSULTANTID": cid,
                "TITLEID": title,
                "START_DATE": start.isoformat(),
                "EVENT_TYPE": event,
                "SALARY": salary,
                "LAST_UPDATE": ts(start, self.rng),
                "_batch": batch,
            }
        )
        self.next_hist_id += 1

    def active_in(self, cid: str, m: date) -> bool:
        """Has any working days in month m (hired by month end, not terminated before month start)."""
        t = self.term[cid]
        return self.hire[cid] <= last_day(m) and (t is None or t >= m)

    # ---------- monthly facts ----------
    def month_rows(self, months: list[date], batch: str) -> None:
        for m in months:
            for cid in list(self.title):
                if not self.active_in(cid, m):
                    continue
                # fraction of the month employed (proration for mid-month hire / termination)
                start = max(self.hire[cid], m)
                end = last_day(m) if self.term[cid] is None else min(self.term[cid], last_day(m))
                frac = ((end - start).days + 1) / last_day(m).day
                title = self.title_at(cid, m)
                share = BILLABLE_MEAN[title] + self.effect[cid] + self.rng.normal(0, 0.06)
                # mild seasonality: December dip, Q2 push
                share += {6: 0.02, 5: 0.02, 12: -0.10, 8: -0.03}.get(m.month, 0.0)
                share = float(np.clip(share, 0.05, 1.18))
                billable = round(STD_HOURS * share * frac, 1)
                total = STD_HOURS * frac * float(self.rng.uniform(1.0, 1.12))
                nonbill = round(max(total - billable, 4.0 * frac), 1)
                self.hours.append(
                    {
                        "CONSULTANTID": cid,
                        "DATE": last_day(m).isoformat(),
                        "BILLABLE_HOURS": billable,
                        "TABLE_NONBILLABLEHOURS": nonbill,
                        "YEARMONTH": m.year * 100 + m.month,
                        "_batch": batch,
                        "_frac": frac,
                    }
                )
                # payroll: paid for every month with employment, prorated
                sal_now = self.salary_at(cid, m)
                amount = sal_now / 12.0 * frac
                if m.month == 12 and self.term[cid] is None:  # year-end bonus for some
                    if self.rng.random() < 0.35:
                        amount += sal_now * float(self.rng.uniform(0.03, 0.10))
                self.payroll.append(
                    {
                        "RECORDID": self.next_pay_id,
                        "CONSULTANTID": cid,
                        "AMOUNT": round(amount, 2),
                        "PAYMENT_DATE": (
                            self.term[cid].isoformat()
                            if self.term[cid] is not None and self.term[cid] <= last_day(m)
                            else last_business_day(m).isoformat()
                        ),
                        "_batch": batch,
                    }
                )
                self.next_pay_id += 1

    def title_at(self, cid: str, m: date) -> str:
        rows = [h for h in self.history if h["CONSULTANTID"] == cid and date.fromisoformat(h["START_DATE"]) <= last_day(m)]
        return max(rows, key=lambda h: h["START_DATE"])["TITLEID"]

    def salary_at(self, cid: str, m: date) -> float:
        # salary effective for the larger part of the month: latest event starting on/before the 15th
        mid = date(m.year, m.month, 15)
        rows = [h for h in self.history if h["CONSULTANTID"] == cid and date.fromisoformat(h["START_DATE"]) <= mid]
        if not rows:
            rows = [h for h in self.history if h["CONSULTANTID"] == cid]
            return min(rows, key=lambda h: h["START_DATE"])["SALARY"]
        return max(rows, key=lambda h: h["START_DATE"])["SALARY"]

    def split_rows(self, n: int, batch: str) -> None:
        """Split n hours rows into two entries (timesheet corrections)."""
        idx = [i for i, r in enumerate(self.hours) if r["_batch"] == batch and r["BILLABLE_HOURS"] > 20]
        pick = self.rng.choice(idx, size=n, replace=False)
        extra = []
        for i in sorted(pick):
            r = self.hours[i]
            share = float(self.rng.uniform(0.15, 0.4))
            b2 = round(r["BILLABLE_HOURS"] * share, 1)
            n2 = round(r["TABLE_NONBILLABLEHOURS"] * share, 1)
            r["BILLABLE_HOURS"] = round(r["BILLABLE_HOURS"] - b2, 1)
            r["TABLE_NONBILLABLEHOURS"] = round(r["TABLE_NONBILLABLEHOURS"] - n2, 1)
            m = date.fromisoformat(r["DATE"])
            extra.append({**r, "DATE": date(m.year, m.month, 15).isoformat(), "BILLABLE_HOURS": b2, "TABLE_NONBILLABLEHOURS": n2})
        self.hours.extend(extra)

    # ---------- batches ----------
    def baseline(self) -> None:
        titles = [t for t, k in TITLE_MIX.items() for _ in range(k)]
        self.rng.shuffle(titles)
        for t in titles:
            lo, hi = TENURE_RANGE[t]
            hy = 2024 - int(self.rng.integers(lo, hi + 1))
            hy = min(hy, 2023)
            self.add_consultant(t, date(2024, 1, 1), hy, "baseline")
        # 4 layoffs: two paid through March, two through April -> 638 payroll rows
        # prefer low-utilization consultants (realistic, and documented)
        ids = sorted(self.title, key=lambda c: self.effect[c])[:20]
        chosen = list(self.rng.choice(ids, size=4, replace=False))
        for cid, d in zip(chosen, [date(2024, 3, 15), date(2024, 3, 29), date(2024, 4, 12), date(2024, 4, 30)]):
            self.term[cid] = d
            self.add_event(cid, self.title[cid], d, "Layoff", self.salary[cid], "baseline")
        self.month_rows(BASE_MONTHS, "baseline")
        need = 658 - sum(1 for r in self.hours if r["_batch"] == "baseline")
        self.split_rows(need, "baseline")

    def update(self) -> None:
        # H1 utilization per consultant drives promotion odds
        h1 = pd.DataFrame([r for r in self.hours if r["_batch"] == "baseline"])
        h1 = h1.groupby("CONSULTANTID").agg(b=("BILLABLE_HOURS", "sum"), f=("_frac", "sum"))
        h1["util"] = h1["b"] / (STD_HOURS * h1["f"])

        # promotions (T1..T5 only, active)
        cands = [c for c in self.title if self.term[c] is None and self.title[c] != "T6"]
        promo_dates = [date(2024, 7, 1)] * 6 + [date(2024, 10, 1)] * 6 + [date(2024, 8, 19), date(2024, 11, 11)]
        base_p = {"T1": 0.30, "T2": 0.22, "T3": 0.16, "T4": 0.10, "T5": 0.06}
        weights = []
        for c in cands:
            util_z = (h1.loc[c, "util"] - h1["util"].mean()) / h1["util"].std()
            tenure = 2024 - self.title_since[c].year
            w = base_p[self.title[c]] * np.exp(0.35 * util_z) * (1.0 + 0.08 * min(tenure, 5))
            weights.append(w)
        weights = np.array(weights) / np.sum(weights)
        promoted = list(self.rng.choice(cands, size=len(promo_dates), replace=False, p=weights))

        # new hires: 6 (two of them mid-month)
        hire_plan = [
            ("T1", date(2024, 7, 1)), ("T1", date(2024, 9, 1)), ("T2", date(2024, 8, 12)),
            ("T1", date(2024, 9, 1)), ("T3", date(2024, 10, 21)), ("T2", date(2024, 11, 1)),
        ]
        # layoffs: 3
        lay_cands = [c for c in self.title if self.term[c] is None and c not in promoted]
        lay_cands = sorted(lay_cands, key=lambda c: self.effect[c])[:25]
        laid = list(self.rng.choice(lay_cands, size=3, replace=False))
        lay_dates = [date(2024, 8, 30), date(2024, 10, 15), date(2024, 12, 13)]

        events = []  # (date, kind, payload)
        for c, d in zip(promoted, sorted(promo_dates)):
            events.append((d, "promo", c))
        for t, d in hire_plan:
            events.append((d, "hire", t))
        for c, d in zip(laid, lay_dates):
            events.append((d, "layoff", c))
        events.sort(key=lambda e: e[0])

        for d, kind, p in events:
            if kind == "promo":
                cid = p
                cur = self.title[cid]
                nxt = f"T{int(cur[1]) + 1}"
                raise_pct = float(self.rng.uniform(0.08, 0.15))
                lo, _ = SALARY_BAND[nxt]
                # newly promoted people may sit slightly below the new band's floor
                new_sal = round_salary(max(self.salary[cid] * (1 + raise_pct), lo * 0.92))
                self.title[cid] = nxt
                self.salary[cid] = new_sal
                self.title_since[cid] = d
                self.add_event(cid, nxt, d, "Promotion", new_sal, "update")
            elif kind == "hire":
                self.add_consultant(p, d, 2024, "update")
            else:
                cid = p
                self.term[cid] = d
                self.add_event(cid, self.title[cid], d, "Layoff", self.salary[cid], "update")

        # promotions: CONSULTANT.LAST_UPDATE would change in an operational system;
        # we keep CONSULTANT rows append-only and record changes in history only.
        self.month_rows(UPD_MONTHS, "update")
        self.split_rows(12, "update")

    # ---------- output ----------
    def write(self) -> dict:
        OUT_BASE.mkdir(parents=True, exist_ok=True)
        OUT_UPD.mkdir(parents=True, exist_ok=True)
        tables = {
            "CONSULTANT": (pd.DataFrame(self.consultants), "CONSULTANTID"),
            "CONSULTANTTITLEHISTORY": (pd.DataFrame(self.history), "RECORDID"),
            "NON_BILLABLE_HOURS": (pd.DataFrame(self.hours).drop(columns="_frac"), None),
            "PAYROLL": (pd.DataFrame(self.payroll), "RECORDID"),
        }
        counts = {}
        for name, (df, key) in tables.items():
            if name == "NON_BILLABLE_HOURS":
                df = df.sort_values(["YEARMONTH", "CONSULTANTID", "DATE"]).reset_index(drop=True)
            elif key:
                df = df.sort_values(key).reset_index(drop=True)
            for batch, out in (("baseline", OUT_BASE), ("update", OUT_UPD)):
                part = df[df["_batch"] == batch].drop(columns="_batch")
                part.to_csv(out / f"{name}.csv", index=False)
                counts[(batch, name)] = len(part)
        # static lookup tables: baseline only
        pd.DataFrame(TITLES, columns=["TITLEID", "TITLE_NAME"]).to_csv(OUT_BASE / "TITLE.csv", index=False)
        pd.DataFrame(BUSINESS_UNITS, columns=["BUSINESSUNITID", "BUSINESS_UNIT_NAME"]).to_csv(OUT_BASE / "BUSINESSUNIT.csv", index=False)
        counts[("baseline", "TITLE")] = 6
        counts[("baseline", "BUSINESSUNIT")] = 4
        return counts


def main() -> None:
    g = Gen()
    g.baseline()
    g.update()
    counts = g.write()
    for (batch, name), n in sorted(counts.items()):
        print(f"{batch:9s} {name:24s} {n:5d}")


if __name__ == "__main__":
    main()
