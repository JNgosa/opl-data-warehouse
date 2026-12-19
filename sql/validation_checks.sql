-- Check the last column has no hidden characters (length should be 0, 2 or 3)
SELECT Sanctioned, LENGTH(Sanctioned) AS len, COUNT(*) AS n
FROM opl_raw.openipf
GROUP BY Sanctioned, LENGTH(Sanctioned);
