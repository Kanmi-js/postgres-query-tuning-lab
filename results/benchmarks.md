| Stage | Query | Indexes | Median execution time |
|---|---|---|---|
| 0 | Original | Initial | 159.4 ms |
| 1 | Sargable date range | Initial | 176.5 ms |
| 2 | Tuned (sargable + LATERAL) | Initial | 140.6 ms |
| 3 | Original | + covering & partial | 85.4 ms |
| 4 | Sargable date range | + covering & partial | 87.4 ms |
| 5 | Tuned (sargable + LATERAL) | + covering & partial | 40.0 ms |
