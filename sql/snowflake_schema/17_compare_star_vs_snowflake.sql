/*
Purpose : Answer the same question in both models to compare query complexity
          and speed. Question: Raw results per meet country, top 10.
Run     : Any time after both models are built. Read-only.
*/

-- STAR: 2 joins (fact -> meet, fact -> equipment). Country is stored on dim_meet.
SELECT
    m.meet_country,
    COUNT(*) AS raw_results
FROM opl_dw_star.fact_result   f
JOIN opl_dw_star.dim_meet      m  ON m.meet_key      = f.meet_key
JOIN opl_dw_star.dim_equipment eq ON eq.equipment_key = f.equipment_key
WHERE eq.equipment = 'Raw'
GROUP BY m.meet_country
ORDER BY raw_results DESC
LIMIT 10;

-- SNOWFLAKE: 5 joins (fact -> meet -> town -> state -> country, plus equipment)
SELECT
    c.country_name AS meet_country,
    COUNT(*)       AS raw_results
FROM opl_dw_snowflake.fact_result   f
JOIN opl_dw_snowflake.dim_meet      m  ON m.meet_key       = f.meet_key
JOIN opl_dw_snowflake.dim_town      t  ON t.town_key       = m.town_key
JOIN opl_dw_snowflake.dim_state     st ON st.state_key     = t.state_key
JOIN opl_dw_snowflake.dim_country   c  ON c.country_key    = st.country_key
JOIN opl_dw_snowflake.dim_equipment eq ON eq.equipment_key = f.equipment_key
WHERE eq.equipment = 'Raw'
GROUP BY c.country_name
ORDER BY raw_results DESC
LIMIT 10;