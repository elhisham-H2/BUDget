# Early test run

A small simulation behind the capstone proposal. It compares three ways of working out what's safe to spend on made-up budgets. No real people or real budgets are used.

| Method | Days below zero |
| :--- | ---: |
| Daily average (what the app does today) | 4.7% |
| Payday-aware | 1.7% |
| Forecast | 0.1% |

1,000 made-up people, 200 for each of 5 pay patterns, for 52 weeks. The first 8 weeks only build history.

**It isn't proof.** Paydays are known ahead of time, people always obey the number, & the pay patterns are assumptions. About 1 in 4 made-up people had more days below zero with the payday-aware method than with the daily average.

```bash
cd docs/research
python3 bigrun.py
```
