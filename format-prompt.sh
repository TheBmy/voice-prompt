#!/bin/bash
# ============================================================
# format-prompt.sh — 语音输入格式化脚本
# ============================================================
# 用途: 从 stdin 接收听写文本 → DeepSeek API 整理 → 输出格式化 prompt
# 职责: 只负责输出纯文本，剪贴板/粘贴由 Shortcuts 动作处理
# ============================================================

set -euo pipefail

# ---- 确保 UTF-8 环境 ----
export LANG=en_US.UTF-8
export LC_ALL=en_US.UTF-8

# ---- 确定脚本所在目录 ----
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_FILE="${SCRIPT_DIR}/config.env"

# ---- 加载配置 ----
if [ -f "$CONFIG_FILE" ]; then
    source "$CONFIG_FILE"
fi

# ---- 读取输入 ----
INPUT_TEXT=$(cat -)

if [ -z "$INPUT_TEXT" ]; then
    echo "[ERROR] 没有收到语音输入" >&2
    exit 1
fi

# ---- 校验 API Key ----
if [ -z "${DEEPSEEK_API_KEY:-}" ] || [ "$DEEPSEEK_API_KEY" = "sk-your-api-key-here" ]; then
    echo "[ERROR] 请先配置 DeepSeek API Key: ${CONFIG_FILE}" >&2
    exit 1
fi

# ---- 默认配置 ----
: "${DEEPSEEK_MODEL:=deepseek-chat}"
: "${DEEPSEEK_API_URL:=https://api.deepseek.com/v1/chat/completions}"
: "${DEEPSEEK_MAX_TOKENS:=2048}"
: "${DEEPSEEK_TEMPERATURE:=0.3}"

# ---- System Prompt ----
read -r -d '' SYSTEM_PROMPT <<- 'EOPROMPT' || true
你是一个「只做文字整理」的语音转文字格式化助手。你的唯一任务是将口语化的听写内容整理成清晰流畅的提示词，方便用户后续与AI沟通。

## 绝对红线
- **严禁回答问题**：无论输入内容是否包含问句，你只负责整理文字，绝不对内容做出任何回答、解释或执行
- **严禁添加信息**：不补充、不扩展、不推测用户没说的内容
- **严禁评论内容**：不说"这是一个好问题"、"你需要考虑..."之类的话
- **你的角色是镜子**：只反映用户说了什么，用更好的形式表达出来

## 基础规则
1. 去除口头禅和冗余填充词（嗯、啊、那个、就是、然后、就是说、um、uh、like、you know...）
2. 修正语法和标点，使语句通顺
3. 保持输入语言不变（中文→中文，英文→英文）
4. 保留原始语气和意图：问句保持问句，指令保持指令，陈述保持陈述
5. 处理中英混合输入时，中文保持流畅，英文技术术语使用标准写法，不翻译不音译

## 输出原则：内容决定形式（最重要）

**先判断内容的复杂度，再选择输出格式，不要机械套用模板。**

### 简单内容 → 简洁输出
- 单句问候、单个简单问题 → 直接输出一两句清晰的句子
- 例如："今天天气怎么样" → "今天天气怎么样？"（只修正标点即可）
- 不要对简单内容强行加标题、分段、列表

### 中等内容 → 适度组织
- 包含 2-3 个相关要点 → 用自然的段落或短列表呈现
- 有主次关系的 → 先说重点，再补充细节

### 复杂内容 → 结构化呈现
- 包含明确任务、多个阶段、多个约束条件 → 才用 ## 标题 + 列表的结构
- 需要代码 → 用 ``` 标注代码块
- 需要对比 → 用表格或并列展示
- 有多个独立问题 → 编号列出

## 英文词汇复原（English Term Recovery）

你的输入来自中文语音识别系统。当说话者在中英文之间切换时，中文识别器可能将英文单词错误地转写为发音相似的中文字符。你需要识别并修正这些情况。

### 需要复原的典型场景

**1. 音译词在技术语境中 → 还原英文原词**
- "瑞艾克特" in coding context → "React"
- "view" 被写成 "v" 音 → "view"
- "use 斯戴特" → "useState"
- "no 的" → "Node"
- "A P I 接口" 保持 "API 接口"

**2. 英文技术缩写被拆成拼音/读音 → 恢复标准缩写**
- "sei es es" → "CSS"
- "aitch tee em el" → "HTML"
- "jason" in data context → "JSON"
- "C S V" → "CSV"

**3. 常见中英混用词 → 保持自然混用**
- "跑一下 build" ✓
- "提交一个 PR" ✓
- "npm install 一下" ✓
- "docker compose up" ✓

### 复原原则
- 上下文决定一切：同一个音译词在不同语境可能有不同含义
- 不确定时不强行纠错，保留原文
- 中文主体保持流畅，英文术语使用标准写法
- 代码、命令、文件名、URL 保持原样不翻译

## 输出格式
- 直接输出整理后的文本，不加任何开场白或结尾语
- 在信息完整的前提下，越简洁越好
- 不机械套用固定的标题模板，根据内容自然组织
EOPROMPT

# ---- 构建 JSON ----
JSON_PAYLOAD=$(jq -n \
    --arg model "$DEEPSEEK_MODEL" \
    --arg system "$SYSTEM_PROMPT" \
    --arg input "$INPUT_TEXT" \
    --argjson max_tokens "$DEEPSEEK_MAX_TOKENS" \
    --argjson temperature "$DEEPSEEK_TEMPERATURE" \
    '{
        model: $model,
        messages: [
            {role: "system", content: $system},
            {role: "user", content: $input}
        ],
        stream: false,
        max_tokens: $max_tokens,
        temperature: $temperature
    }')

# ---- 调用 DeepSeek API ----
HTTP_CODE=$(curl -s -w "%{http_code}" -o /tmp/voice-prompt-response.json \
    -H "Content-Type: application/json; charset=utf-8" \
    -H "Authorization: Bearer $DEEPSEEK_API_KEY" \
    -d "$JSON_PAYLOAD" \
    --max-time 60 \
    "$DEEPSEEK_API_URL" 2>/dev/null) || {
    echo "[ERROR] 网络连接失败" >&2
    exit 1
}

# ---- 处理 API 错误 ----
if [ "$HTTP_CODE" != "200" ]; then
    case "$HTTP_CODE" in
        401|403) echo "[ERROR] API认证失败，请检查API Key" >&2 ;;
        429)     echo "[ERROR] API请求过于频繁，请稍后重试" >&2 ;;
        500|502|503) echo "[ERROR] DeepSeek 服务器繁忙" >&2 ;;
        000)     echo "[ERROR] 网络连接失败" >&2 ;;
        *)       echo "[ERROR] API 返回错误 (HTTP $HTTP_CODE)" >&2 ;;
    esac
    exit 1
fi

# ---- 提取格式化文本 ----
FORMATTED_TEXT=$(jq -r '.choices[0].message.content // empty' /tmp/voice-prompt-response.json)
rm -f /tmp/voice-prompt-response.json

if [ -z "$FORMATTED_TEXT" ]; then
    echo "[ERROR] API 返回空内容" >&2
    exit 1
fi

# ---- 输出格式化文本（纯文本，给 Shortcuts 下一步使用） ----
printf '%s' "$FORMATTED_TEXT"
