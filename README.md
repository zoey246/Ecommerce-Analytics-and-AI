# 🛒 Global E-Commerce 端到端数据分析与 AI 智能问数平台

## 📌 项目概述
基于 100 万+ 行电商订单商品明细数据，构建从数仓建模、SQL 深度洞察、Tableau 交互看板，到 LLM 智能问数应用的全链路商业分析闭环。

## 🛠️ 技术栈
- **数据处理**：Python (Pandas, Numpy), MySQL
- **BI 可视化**：Tableau (交互式 Dashboard, 全局联动)
- **AI 数据产品**：Streamlit, DeepSeek API, Prompt Engineering

## 💡 核心业务洞察 (Highlights)
1. **财务反噬**：发现折扣超过 10% 后，利润率暴跌 13%（从45%降至32%），且未带来显著单量增长，建议严控大额折扣。
2. **消费心理**：分期用户客单价（$472）比非分期（$359）高出 31%，建议将“分期免息”作为高客单品类核心营销抓手。
3. **供应链预警**：发现部分高销商品库存销量比高达 168，存在严重资金占用，建议立即清仓并停止采购。
4. **算法反思**：通过 Apriori 挖掘购物篮，发现商品购买行为独立（Lift<1），指导业务放弃无效跨品类捆绑，转向单品促销。

## 🤖 AI 架构创新
利用 Streamlit + DeepSeek 搭建“双 Agent”架构：
- **生成 Agent**：严格注入 System Prompt 防止数据聚合幻觉，自动生成 Pandas 代码并绘图。
- **洞察 Agent**：读取图表数据，自动生成专业的商业归因与落地建议（见截图）。

## 📸 成果展示
### Tableau 全景看板
![Tableau Dashboard](<Global 成果展示/E-Commerce 经营与用户体验全景看板.png>)

### AI 智能问数平台
![AI 界面1](成果展示/app截图界面1.png)
![AI 界面2](成果展示/app截图界面2.png)
![AI 界面3](成果展示/app截图界面3.png)
