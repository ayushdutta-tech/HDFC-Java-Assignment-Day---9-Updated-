USE assignment;
SELECT 
    c.ClaimID,
    c.PolicyNumber,
    c.ClaimType,
    c.Timestamp,
    CASE 
        WHEN c.Timestamp BETWEEN p.StartDate AND p.EndDate THEN 'Within Coverage'
        ELSE 'Outside Coverage'
    END AS CoverageStatus
FROM claims c
JOIN policies p ON c.PolicyNumber = p.PolicyNumber;


WITH CustomerClaims AS (
    SELECT 
        cu.Region,
        cu.CustomerName,
        cu.CustomerID,
        SUM(c.ClaimAmount) AS TotalClaimAmount
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
    JOIN customers cu ON p.CustomerID = cu.CustomerID
    GROUP BY cu.Region, cu.CustomerName, cu.CustomerID
),
Ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY Region ORDER BY TotalClaimAmount DESC) AS RankInRegion
    FROM CustomerClaims
)
SELECT Region, CustomerName, TotalClaimAmount, RankInRegion
FROM Ranked
WHERE RankInRegion <= 2;



SELECT 
    p.PolicyNumber,
    cu.CustomerName,
    p.StartDate,
    p.EndDate
FROM policies p
JOIN customers cu ON p.CustomerID = cu.CustomerID
LEFT JOIN claims c ON p.PolicyNumber = c.PolicyNumber
WHERE CURDATE() BETWEEN p.StartDate AND p.EndDate
  AND c.ClaimID IS NULL;


WITH UrgentClaims AS (
    SELECT 
        c.ClaimID,
        c.Timestamp,
        p.CustomerID
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
    WHERE c.PriorityFlag = 'URGENT'
),
ClaimPairs AS (
    SELECT 
        uc1.CustomerID,
        uc1.Timestamp AS ClaimDate1,
        uc2.Timestamp AS ClaimDate2
    FROM UrgentClaims uc1
    JOIN UrgentClaims uc2 
        ON uc1.CustomerID = uc2.CustomerID 
        AND uc2.Timestamp BETWEEN uc1.Timestamp AND DATE_ADD(uc1.Timestamp, INTERVAL 30 DAY)
),
WindowCounts AS (
    SELECT 
        CustomerID,
        MIN(ClaimDate1) AS EarliestClaimDateInWindow,
        MAX(ClaimDate2) AS LatestClaimDateInWindow,
        COUNT(*) AS TotalUrgentClaims
    FROM ClaimPairs
    GROUP BY CustomerID, ClaimDate1
    HAVING TotalUrgentClaims > 2
)
SELECT 
    wc.CustomerID,
    cu.CustomerName,
    wc.TotalUrgentClaims,
    wc.EarliestClaimDateInWindow,
    wc.LatestClaimDateInWindow
FROM WindowCounts wc
JOIN customers cu ON wc.CustomerID = cu.CustomerID;



WITH ClaimPremium AS (
    SELECT 
        c.ClaimID,
        c.ClaimType,
        c.ClaimAmount,
        p.PremiumAmount,
        ROUND(c.ClaimAmount / p.PremiumAmount, 2) AS Ratio
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
),
Ranked AS (
    SELECT *,
           RANK() OVER (PARTITION BY ClaimType ORDER BY Ratio DESC) AS RankInType
    FROM ClaimPremium
)
SELECT ClaimID, ClaimType, ClaimAmount, PremiumAmount, Ratio, RankInType
FROM Ranked;


WITH AvgStats AS (
    SELECT 
        cu.CustomerID,
        cu.CustomerName,
        AVG(c.ClaimAmount) AS AvgClaimAmount,
        AVG(p.PremiumAmount) AS AvgPremiumAmount
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
    JOIN customers cu ON p.CustomerID = cu.CustomerID
    GROUP BY cu.CustomerID, cu.CustomerName
),
FilteredCustomers AS (
    SELECT *
    FROM AvgStats
    WHERE AvgClaimAmount > 2 * AvgPremiumAmount
),
LatestClaims AS (
    SELECT 
        p.CustomerID,
        c.PriorityFlag,
        ROW_NUMBER() OVER (PARTITION BY p.CustomerID ORDER BY c.Timestamp DESC) AS rn
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
)
SELECT 
    fc.CustomerID,
    fc.CustomerName,
    fc.AvgClaimAmount,
    fc.AvgPremiumAmount,
    lc.PriorityFlag AS MostRecentClaimPriority
FROM FilteredCustomers fc
JOIN LatestClaims lc ON fc.CustomerID = lc.CustomerID
WHERE lc.rn = 1 AND lc.PriorityFlag = 'NORMAL';


WITH RegionClaims AS (
    SELECT 
        cu.CustomerID,
        cu.Region,
        c.ClaimType,
        c.ClaimAmount
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
    JOIN customers cu ON p.CustomerID = cu.CustomerID
),
RegionPairs AS (
    SELECT DISTINCT 
        r1.Region AS RegionA,
        r2.Region AS RegionB
    FROM customers r1
    JOIN customers r2 ON r1.Region < r2.Region
),
Combined AS (
    SELECT 
        rp.RegionA,
        rp.RegionB,
        rc1.ClaimType,
        SUM(rc1.ClaimAmount) + SUM(rc2.ClaimAmount) AS CombinedClaimAmount
    FROM RegionPairs rp
    JOIN RegionClaims rc1 ON rc1.Region = rp.RegionA
    JOIN RegionClaims rc2 ON rc2.Region = rp.RegionB AND rc1.ClaimType = rc2.ClaimType
    GROUP BY rp.RegionA, rp.RegionB, rc1.ClaimType
)
SELECT * FROM Combined;



SELECT 
    DATE(c.Timestamp) AS ClaimDate,
    COUNT(*) AS TotalClaims,
    SUM(c.ClaimAmount) AS TotalAmount
FROM claims c
GROUP BY DATE(c.Timestamp)
HAVING COUNT(*) > 5 AND SUM(c.ClaimAmount) > 500000;



WITH ClaimTypeCounts AS (
    SELECT 
        p.CustomerID,
        c.ClaimType,
        COUNT(*) AS ct
    FROM claims c
    JOIN policies p ON c.PolicyNumber = p.PolicyNumber
    GROUP BY p.CustomerID, c.ClaimType
),
ValidCustomers AS (
    SELECT CustomerID
    FROM ClaimTypeCounts
    GROUP BY CustomerID
    HAVING COUNT(DISTINCT ClaimType) >= 3
       AND MAX(ct) = 1
)
SELECT 
    cu.CustomerID,
    cu.CustomerName,
    (SELECT COUNT(DISTINCT c.ClaimType)
     FROM claims c
     JOIN policies p ON c.PolicyNumber = p.PolicyNumber
     WHERE p.CustomerID = cu.CustomerID) AS ClaimTypesCount
FROM ValidCustomers vc
JOIN customers cu ON vc.CustomerID = cu.CustomerID;



-- 1NF — All three tables satisfy 1NF: atomic columns, no repeating groups.

-- 2NF — Since each table has a single-column primary key, and no partial dependencies, 2NF is satisfied.

-- 3NF — All non-key columns are fully dependent only on the primary key.
