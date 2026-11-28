# Job Market Analysis in SQL

**Historical skills demand · Salary coverage · Transparent ranking logic**

These analyses use the job-posting warehouse in this repository. The documented snapshot covers **2023 Q1 through 2025 Q2**. Earlier “2026” labels in the exploratory notes describe the write-up, not a verified 2026 data feed.

[Warehouse design and run instructions](../README.md) · [Recorded analysis images](../Images/github_1_1_Project1_EDA.png)

## How to read the evidence

The tables below preserve results recorded in the original project documentation; they were not regenerated during this presentation update. Public source CSVs may change. Geography, job mix and salary-reporting coverage affect interpretation.

The `.sql` files in this folder are exploratory exports containing queries, comments and pasted output; some contain syntax artifacts. Use the clean query blocks below in a connection with the warehouse tables available rather than executing those exports as batch scripts.

## 1. Which skills appear most often?

Count job-to-skill associations for `Data Engineer` postings. The bridge key prevents duplicate `(skill_id, job_id)` pairs in the loaded warehouse; one posting can still contribute to several skills.

```sql
SELECT
    sd.skills,
    COUNT(jpf.*) AS demand_count
FROM job_postings_fact AS jpf
INNER JOIN skills_job_dim AS sjd ON jpf.job_id = sjd.job_id
INNER JOIN skills_dim AS sd ON sjd.skill_id = sd.skill_id
WHERE jpf.job_title_short = 'Data Engineer'
GROUP BY sd.skills
ORDER BY demand_count DESC
LIMIT 10;
```

| Skill | Demand Count |
|-------|-------------|
| SQL | 233,132 |
| Python | 224,102 |
| AWS | 130,205 |
| Azure | 128,822 |
| Spark | 106,904 |
| Java | 69,657 |
| Databricks | 63,012 |
| Snowflake | 60,379 |
| Scala | 57,079 |
| Kafka | 56,410 |

SQL and Python have the largest recorded counts in this result. This does not establish that both occur together in nearly every posting, nor does a snapshot alone establish a hiring trend.

Source notes: [Demand analysis](01_Top_demanded_skils.sql).

## 2. How do reported salaries differ by skill?

The median uses non-null `salary_year_avg` values. In this query, `demand_count` includes postings without salary data, so the `> 200` threshold is **not** a minimum of 200 salary observations.

```sql
SELECT
    sd.skills,
    ROUND(MEDIAN(jpf.salary_year_avg), 1) AS median_salary,
    COUNT(jpf.*) AS demand_count
FROM job_postings_fact AS jpf
INNER JOIN skills_job_dim AS sjd ON jpf.job_id = sjd.job_id
INNER JOIN skills_dim AS sd ON sjd.skill_id = sd.skill_id
WHERE jpf.job_title_short = 'Data Engineer'
GROUP BY sd.skills
HAVING COUNT(jpf.*) > 200
ORDER BY median_salary DESC
LIMIT 25;
```

### Selected recorded results

| Skill | Median Salary | Demand Count |
|-------|--------------|-------------|
| MongoDB | $201,000 | 3,795 |
| Rust | $169,688 | 1,317 |
| Puppet | $157,500 | 1,066 |
| Groovy | $157,500 | 813 |
| Golang | $155,000 | 2,805 |
| Kafka | $147,500 | 56,410 |
| PyTorch | $147,500 | 4,400 |
| Kubernetes | $145,500 | 29,803 |
| Airflow | $145,000 | 54,096 |
| Terraform | $145,000 | 21,683 |

These are selected examples, not the complete ordered top ten. The query does not control for country, seniority or employer, or verify currency normalization. Salary association is not evidence that learning a skill causes a pay increase.

Source notes: [Salary analysis](02_top_paying_skills.sql).

## 3. How can salary and demand be ranked together?

This query filters to salary-reported postings before counting. Its demand denominator therefore differs from the first two queries.

The score is `median_salary × LN(salary_reported_postings) / 1,000,000`. The logarithm reduces the influence of large counts; the formula remains a chosen heuristic rather than an objectively optimal career recommendation.

```sql
SELECT
    sd.skills,
    ROUND(MEDIAN(jpf.salary_year_avg), 1) AS median_salary,
    COUNT(jpf.*) AS demand_count,
    ROUND(LN(COUNT(jpf.*)), 1) AS ln_demand_count,
    ROUND((MEDIAN(jpf.salary_year_avg) * LN(COUNT(jpf.*))) / 1000000, 2) AS optimal_score
FROM job_postings_fact AS jpf
INNER JOIN skills_job_dim AS sjd ON jpf.job_id = sjd.job_id
INNER JOIN skills_dim AS sd ON sjd.skill_id = sd.skill_id
WHERE jpf.job_title_short = 'Data Engineer'
    AND jpf.salary_year_avg IS NOT NULL
GROUP BY sd.skills
HAVING COUNT(jpf.*) > 100
ORDER BY optimal_score DESC
LIMIT 25;
```

| Skill | Median Salary | Demand | Optimal Score |
|-------|--------------|--------|--------------|
| Python | $133,000 | 7,004 | 1.18 |
| Spark | $140,000 | 3,521 | 1.14 |
| AWS | $135,000 | 4,406 | 1.13 |
| SQL | $126,010 | 7,155 | 1.12 |
| Kafka | $147,500 | 1,991 | 1.12 |

Python, Spark, AWS, SQL and Kafka lead this recorded scoring result. The ranking is sensitive to salary coverage and the formula; it does not establish job security, hiring probability or present-day compensation.

Source notes: [Scoring analysis](03_optimal_skills.sql).

## Engineering takeaway

The useful result is a reusable analytical surface with explicit joins, population filters, aggregation rules and interpretable measures. A reviewer can inspect how each answer was produced and where its interpretation stops.

For DuckDB setup, the published MotherDuck share, schema grain and pipeline limits, see the [main README](../README.md).

Built by **Tracy Anne Griffin Manning** · [Portfolio](https://tam-ds.github.io/)
