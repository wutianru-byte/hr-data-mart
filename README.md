# HR Data Mart & Workforce Analytics

Monthly HR data mart for a consulting firm: a dbt + Snowflake star schema for utilization, headcount,
compensation and talent movement, with a Power BI semantic layer on top (in progress).

> Originally built as my module of a team data-warehouse project (USC ISE 558, Spring 2026, Group 14);
> I owned the HR data mart. Team repo: [ise558-deliverable3-dbt](https://github.com/jiagehu330-droid/ise558-deliverable3-dbt).
> This repository is my standalone rebuild and extension. It runs on **synthetic source data**
> that replicates the course schema, because the course data is not redistributable. See [docs/source_data.md](docs/source_data.md).

## Status

- [x] Synthetic source data: baseline (Jan–Jun 2024) + incremental batch (Jul–Dec 2024)
- [ ] Load to Snowflake RAW
- [ ] dbt project: staging → marts, tests
- [ ] Source-vs-mart reconciliation
- [ ] Power BI semantic model, DAX measures, report
- [ ] Metric dictionary

## Regenerate the data

```bash
pip install pandas numpy
python scripts/generate_source_data.py
```
