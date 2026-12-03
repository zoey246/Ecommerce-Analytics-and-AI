################################################
# 模块一：经营大盘分析

WITH MonthlyStats AS (
    SELECT 
        DATE_FORMAT(order_date, '%Y-%m') AS order_month,
        COUNT(DISTINCT order_id) AS order_cnt,
        ROUND(SUM(order_total_amount), 2) AS gmv,
        ROUND(SUM(order_total_profit), 2) AS profit,
        -- 客单价 AOV = 总金额 / 总订单数
        ROUND(SUM(order_total_amount) / COUNT(DISTINCT order_id), 2) AS aov,
        -- 毛利率 = 总利润 / 总金额
        ROUND(SUM(order_total_profit) / SUM(order_total_amount), 4) AS gross_margin
    FROM dim_order
    WHERE order_status != 'Cancelled' -- 剔除取消的订单
    GROUP BY DATE_FORMAT(order_date, '%Y-%m')
)
SELECT 
    order_month,
    order_cnt,
    gmv,
    profit,
    aov,
    gross_margin,
    -- LAG 取上个月数据
    LAG(gmv) OVER (ORDER BY order_month) AS last_month_gmv,
    -- 计算环比增长率 (MoM)
    ROUND((gmv - LAG(gmv) OVER (ORDER BY order_month)) / LAG(gmv) OVER (ORDER BY order_month) * 100, 2) AS gmv_mom_growth_pct
FROM MonthlyStats
ORDER BY order_month;

################################################
# 模块二：商品与利润结构

WITH CategoryStats AS (
    SELECT 
        category,
        SUM(sale_amount) AS total_gmv,
        SUM(sale_profit) AS total_profit,
        -- 毛利率
        ROUND(SUM(sale_profit) / NULLIF(SUM(sale_amount), 0), 4) AS gross_margin,
        -- 退货率（退单数 / 订单数）
        ROUND(SUM(return_quantity) / NULLIF(SUM(sale_quantity), 0), 4) AS return_rate
    FROM dim_product
    GROUP BY category
),
RankedStats AS (
    SELECT 
        *,
        -- 按利润降序，计算累计利润
        SUM(total_profit) OVER (ORDER BY total_profit DESC) AS cum_profit,
        -- 计算总利润
        SUM(total_profit) OVER () AS all_profit
    FROM CategoryStats
)
SELECT 
    category,
    ROUND(total_gmv, 2) AS gmv,
    ROUND(total_profit, 2) AS profit,
    gross_margin,
    return_rate,
    -- 累计利润占比（二八定律：找到贡献80%利润的品类）
    ROUND(cum_profit / all_profit * 100, 2) AS cum_profit_pct,
    CASE 
        WHEN cum_profit / all_profit <= 0.8 THEN '核心A类'
        ELSE '长尾C类' 
    END AS abc_class
FROM RankedStats
ORDER BY total_profit DESC;

################################################
# 模块三：客户价值与分层（RFM 与复购）——失败，转为python分析

WITH RFM_Score AS (
    -- 对轻量级视图进行打分
    SELECT 
        customer_id,
        recency,
        frequency,
        monetary,
        NTILE(5) OVER (ORDER BY recency DESC) AS r_score, 
        NTILE(5) OVER (ORDER BY frequency ASC) AS f_score,
        NTILE(5) OVER (ORDER BY monetary ASC) AS m_score
    FROM view_rfm_base
)
SELECT 
    CASE 
        WHEN r_score = 5 AND f_score = 5 AND m_score = 5 THEN '1_重要价值客户'
        WHEN r_score = 5 AND f_score <= 2 THEN '2_新客/潜力'
        WHEN r_score <= 2 AND f_score = 5 AND m_score = 5 THEN '3_重要挽留客户'
        WHEN r_score <= 2 AND f_score <= 2 THEN '4_流失客户'
        ELSE '5_一般客户'
    END AS customer_segment,
    COUNT(customer_id) AS customer_cnt,
    ROUND(SUM(monetary), 2) AS total_gmv,
    ROUND(AVG(monetary), 2) AS avg_ltv, 
    ROUND(AVG(recency), 1) AS avg_recency_days
FROM RFM_Score
GROUP BY 
    CASE 
        WHEN r_score = 5 AND f_score = 5 AND m_score = 5 THEN '1_重要价值客户'
        WHEN r_score = 5 AND f_score <= 2 THEN '2_新客/潜力'
        WHEN r_score <= 2 AND f_score = 5 AND m_score = 5 THEN '3_重要挽留客户'
        WHEN r_score <= 2 AND f_score <= 2 THEN '4_流失客户'
        ELSE '5_一般客户'
    END
ORDER BY customer_cnt DESC;

################################################
# 模块四：营销转化与履约体验

-- 分析不同营销渠道和优惠券的转化质量
SELECT 
    m.campaign_source AS 营销渠道,
    m.coupon_used AS 是否用券,
    COUNT(DISTINCT m.order_id) AS 订单数,
    -- 关联订单表拿到金额和退货状态
    ROUND(SUM(o.order_total_amount), 2) AS GMV,
    ROUND(SUM(o.order_total_amount) / COUNT(DISTINCT m.order_id), 2) AS AOV客单价,
    ROUND(SUM(CASE WHEN o.order_status = 'Returned' THEN 1 ELSE 0 END) / COUNT(DISTINCT m.order_id), 4) AS 退货率
FROM fact_marketing m
LEFT JOIN dim_order o ON m.order_id = o.order_id
WHERE o.order_status != 'Cancelled'
GROUP BY m.campaign_source, m.coupon_used
HAVING GMV > 10000 -- 过滤掉样本量太小的渠道
ORDER BY GMV DESC;

-- 分析物流时效对用户体验的影响（基于订单表）
SELECT 
    CASE 
        WHEN delivery_days <= 3 THEN '1_0-3天 (极速)'
        WHEN delivery_days <= 7 THEN '2_4-7天 (正常)'
        WHEN delivery_days <= 14 THEN '3_8-14天 (偏慢)'
        ELSE '4_14天以上 (极慢)'
    END AS 物流时效,
    COUNT(DISTINCT order_id) AS 订单数,
    -- 没有 rating 字段，用客服工单率评估体验
    ROUND(SUM(CASE WHEN support_ticket_created = 'Yes' THEN 1 ELSE 0 END) / COUNT(DISTINCT order_id), 4) AS 工单率_客服介入率,
    ROUND(SUM(CASE WHEN order_status = 'Returned' THEN 1 ELSE 0 END) / COUNT(DISTINCT order_id), 4) AS 退货率
FROM dim_order
WHERE order_status != 'Cancelled'
GROUP BY 
    CASE 
        WHEN delivery_days <= 3 THEN '1_0-3天 (极速)'
        WHEN delivery_days <= 7 THEN '2_4-7天 (正常)'
        WHEN delivery_days <= 14 THEN '3_8-14天 (偏慢)'
        ELSE '4_14天以上 (极慢)'
    END
ORDER BY 物流时效;

################################################
# 不同视角解析

################################################
# 一、财务视角：折扣的反噬

SELECT 
    CASE 
        WHEN discount_percent = 0 THEN '0_无折扣'
        WHEN discount_percent <= 10 THEN '1_轻微折扣(1-10%)'
        WHEN discount_percent <= 30 THEN '2_中度折扣(11-30%)'
        ELSE '3_重度折扣(>30%)'
    END AS discount_level,
    COUNT(DISTINCT order_id) AS order_cnt,
    ROUND(SUM(profit_usd), 2) AS total_profit,
    ROUND(AVG(profit_margin_percent), 4) AS avg_margin
FROM dwd_order_item
GROUP BY discount_level
ORDER BY discount_level;

################################################
# 二、风控视角：欺诈风控分布

SELECT 
    payment_method,
    device_type,
    ROUND(AVG(fraud_risk_score), 4) AS avg_risk_score,
    SUM(CASE WHEN fraud_risk_score > 0.8 THEN 1 ELSE 0 END) AS high_risk_orders
FROM dwd_order_item
GROUP BY payment_method, device_type
HAVING high_risk_orders > 100
ORDER BY avg_risk_score DESC;

################################################
# 三、供应链视角：库存挤压风险

SELECT 
    product_name,
    category,
    SUM(stock_quantity) AS current_stock,
    SUM(quantity) AS sold_qty,
    ROUND(SUM(stock_quantity) / NULLIF(SUM(quantity), 0), 2) AS stock_to_sales_ratio
FROM dwd_order_item
GROUP BY product_name, category
HAVING sold_qty > 100
ORDER BY stock_to_sales_ratio DESC
LIMIT 20; -- 看看滞销王是谁

################################################
# 四、心里视角：分期是客单率的杠杆

SELECT 
    installment_plan,
    COUNT(DISTINCT order_id) AS orders,
    ROUND(AVG(order_total_amount), 2) AS avg_aov,
    ROUND(SUM(order_total_amount), 2) AS total_gmv
FROM dim_order
GROUP BY installment_plan
ORDER BY avg_aov DESC;
