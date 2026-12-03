import streamlit as st
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
from openai import OpenAI
import re

# ==========================================
# 1. 页面基础配置
# ==========================================
st.set_page_config(page_title="AI 电商数据专家", page_icon="🛒", layout="wide")
st.title("🛒 Global E-Commerce AI 智能问数平台")
st.markdown("基于 100 万行商品明细大表，AI 自动生成图表，并直接提供业务洞察。")

# ==========================================
# 2. 侧边栏配置
# ==========================================
with st.sidebar:
    st.header("⚙️ 配置")
    api_key = st.text_input("输入 LLM API Key:", type="password")
    base_url = st.text_input("API Base URL:", value="https://api.deepseek.com")
    model_name = st.text_input("模型名称:", value="deepseek-chat")
    
    st.markdown("---")
    st.markdown("### 💡 试试这样问：")
    st.markdown("- 统计每个国家的总GMV，画柱状图。")
    st.markdown("- 对比用券和不用券的客单价。")

# ==========================================
# 3. 数据加载
# ==========================================
@st.cache_data(show_spinner="正在加载数据...")
def load_data():
    df = pd.read_csv("sample_data.csv", encoding='utf-8-sig')
    df['order_date'] = pd.to_datetime(df['order_date'])
    return df

try:
    df = load_data()
    st.success(f"数据加载成功！当前共 {len(df):,} 行数据。")
except Exception as e:
    st.error(f"数据加载失败: {e}")
    st.stop()

# ==========================================
# 4. 核心交互逻辑
# ==========================================
if prompt := st.chat_input("输入你想分析的电商问题..."):
    if not api_key:
        st.warning("请先在左侧输入 API Key！")
        st.stop()

    st.chat_message("user").markdown(prompt)
    
    with st.chat_message("assistant"):
        # 初始化客户端
        client = OpenAI(api_key=api_key, base_url=base_url)
        
        # ---------- 阶段一：生成代码并执行 ----------
        with st.spinner("AI 正在思考并生成代码..."):
            columns_str = ", ".join(df.columns.tolist())
            
            # 核心修改：强制 AI 必须把画图的数据存进 result_df
            system_prompt = f"""
            你是一个资深 Python 数据分析师。
            用户会提供一个 Pandas DataFrame，变量名为 `df`。
            当前 df 包含的列名有：{columns_str}。
            
            【业务规则】：
            1. 如果要算“订单数”，必须用去重计数：`df['order_id'].nunique()`。
            2. 算客单价时，总金额除以订单数。
            3. 算退货率时，基于 `return_reason` 不为空。
            4. 如果需要画图，使用 matplotlib，并将画好的图表对象赋给变量 `fig`。
            5. 如果需要输出表格，将结果存入变量 `result_df`。
            6. 如果需要输出文字，将结果存入变量 `result_text`。
            
            【输出要求】：
            请**只输出**可以执行的 Python 代码，不要任何 Markdown 标记（如 ```python ）。
            1. 如果需要画图，使用 matplotlib，将图表对象赋给变量 `fig`。
            2. **极其重要**：无论你是否画图，都**必须**将图表或统计结果背后的聚合数据赋给变量 `result_df`（用于后续业务分析）。
            3. 不要输出任何解释性的废话，直接以 import 或代码赋值开始。
            """

            try:
                response = client.chat.completions.create(
                    model=model_name,
                    messages=[
                        {"role": "system", "content": system_prompt},
                        {"role": "user", "content": prompt}
                    ],
                    temperature=0,
                )
                
                code = response.choices[0].message.content.strip()
                code = re.sub(r'^```python\n', '', code)
                code = re.sub(r'^```\n', '', code)
                code = re.sub(r'\n```$', '', code)
                
                with st.expander("🕵️ 查看 AI 生成的代码"):
                    st.code(code, language='python')

                # 准备执行环境
                plt.rcParams['font.sans-serif'] = ['SimHei']
                plt.rcParams['axes.unicode_minus'] = False
                local_vars = {"df": df, "pd": pd, "np": np, "plt": plt}
                
                # 动态执行代码
                exec(code, {}, local_vars)
                
                # 渲染图表和数据表
                if "fig" in local_vars:
                    st.pyplot(local_vars["fig"])
                if "result_df" in local_vars:
                    st.dataframe(local_vars["result_df"])
                
            except Exception as e:
                st.error(f" 代码执行报错：{e}")
                st.exception(e)
                st.stop()

        # ---------- 阶段二：业务洞察分析 ----------
        if "result_df" in local_vars:
            with st.spinner("🧠 AI 正在进行深度业务归因分析..."):
                st.markdown("---")
                st.subheader("💡 AI 业务洞察与改进建议")
                
                # 提取跑出来的数据（仅取前 10 行转为 markdown，防止 Token 超限）
                # 正确写法（无需安装额外库）
                data_sample = local_vars["result_df"].head(10).to_string(index=False)
                
                insight_prompt = f"""
                你是一个拥有10年经验的大厂资深电商商业分析师。
                用户刚才问的问题是："{prompt}"
                系统从百万级数据库查询后，得到了如下的数据结果（节选）：
                {data_sample}

                请你基于上述数据和原始问题，输出一段极具商业价值的分析报告。
                要求：
                1. 用 1-2 句话指出数据反映的最核心现象（如：渠道差异、二八定律、异常暴跌等）。
                2. 给出 2 条具体的、可直接落地的业务改进建议（例如：优化营销预算、改进供应链、针对某类用户召回等）。
                3. 语气要专业、犀利，直接说重点，不要输出任何代码。
                """
                
                insight_response = client.chat.completions.create(
                    model=model_name,
                    messages=[{"role": "user", "content": insight_prompt}],
                    temperature=0.3,
                )
                
                # 渲染 AI 的业务建议
                st.markdown(insight_response.choices[0].message.content)
        else:
            st.info("提示：系统未提取到用于生成图表的结构化数据（result_df），无法进行二次业务分析。")