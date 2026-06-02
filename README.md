# voice-prompt

## 🎤 语音 → 结构化 Prompt（零额外软件）

基于 macOS 原生能力 + DeepSeek API，一键将口语转成清晰的结构化提示词。不需要安装任何额外软件。

---

## 工作流程

```
按快捷键 → 说话 → 点完成 → 检查文字（可修改）→ 自动格式化 → 替换到光标处
```

---

## 系统架构

```
用户说话 → macOS 听写 → Shortcuts 编排 → DeepSeek API 格式化 → 切回粘贴
```

| 层级 | 技术 | 职责 |
|------|------|------|
| 语音采集 | macOS 系统 Dictation | 中英文混合识别，离线+在线双引擎 |
| 编排调度 | macOS Shortcuts.app | 6 步管道：记状态→听写→确认→调API→复制→粘贴 |
| AI 格式化 | DeepSeek API (deepseek-v4-flash) | 去口头禅、修正语法、动态结构化 |
| 输出 | AppleScript + Clipboard | 自动切回原 app，Cmd+V 粘贴 |

---

## 前置条件

| 条件 | 说明 |
|------|------|
| macOS 系统 | 自带 Shortcuts.app、Dictation |
| DeepSeek API Key | https://platform.deepseek.com/api_keys |
| 辅助功能权限 | 系统设置 → 隐私与安全性 → 辅助功能 → 添加 Shortcuts.app |

---

## 安装步骤

### 1. 克隆仓库

```bash
git clone https://github.com/TheBmy/voice-prompt.git
cd voice-prompt
```

### 2. 配置 API Key

```bash
cp config.example.env config.env
chmod 600 config.env
# 编辑 config.env，填入你的 DeepSeek API Key
```

### 3. 设置脚本权限

```bash
chmod 755 format-prompt.sh
```

### 4. 创建 Shortcut

打开 **Shortcuts.app**，新建 Shortcut，命名 `voice`，按以下顺序添加 6 个动作：

#### 步骤 1：保存当前 App

| 动作 | Run AppleScript |
|------|----------------|

```applescript
tell application "System Events"
    set frontAppName to name of first application process whose frontmost is true
end tell
set theFile to "/tmp/voice-prompt-target.txt"
do shell script "echo " & quoted form of frontAppName & " > " & quoted form of theFile
```

#### 步骤 2：Dictate Text（听写）

| Language | Chinese (Simplified) |
|----------|----------------------|
| 停止方式 | **Tap to Stop**（点击完成） |

> ⚠️ 选 "Tap to Stop"，不要选 "After Pause"，否则停顿就截断。

#### 步骤 3：Ask for Input（确认）

| Prompt | `检查听写内容（可直接修改）：` |
|--------|------------------------------|
| Default Answer | **Shortcut Input** → 选择上方 Dictated Text 变量 |

> 🔑 点"完成"→ 继续格式化；点"取消"→ 终止。

#### 步骤 4：Run Shell Script（调用 API）

| Shell | `/bin/zsh` |
|-------|------------|
| Input | **Shortcut Input**（Ask for Input 的输出） |

```bash
bash /Users/qingcongsuiyue/Desktop/my_projiect/voice-prompt/format-prompt.sh
```

#### 步骤 5：Copy to Clipboard

Shortcuts 原生动作，无需配置。

#### 步骤 6：切回 App + 粘贴

| 动作 | Run AppleScript |
|------|----------------|

```applescript
set theFile to "/tmp/voice-prompt-target.txt"
set targetApp to (do shell script "cat " & quoted form of theFile)
tell application targetApp
    activate
end tell
delay 0.3
tell application "System Events"
    keystroke "v" using command down
end tell
```

### 5. 绑定全局快捷键

- Shortcuts.app → 打开 "voice" → 点 ⓘ → 勾选 **"Use as Quick Action"**
- 系统设置 → 键盘 → 键盘快捷键 → 服务 → 找到 "voice" → 设置快捷键（建议 `⌘⇧Space`）

### 6. 授权辅助功能

- 系统设置 → 隐私与安全性 → 辅助功能
- 添加 `/System/Applications/Shortcuts.app` 并勾选

---

## 文件结构

```
voice-prompt/
├── format-prompt.sh      # 核心格式化脚本（755）
├── config.env            # API Key 配置（600，不入库）
├── config.example.env   # 配置模板
├── architecture.html    # 架构全景文档（浏览器打开）
└── README.md            # 本文档
```

---

## System Prompt 设计（v3）

```
角色：只做文字整理的镜子，不做回答
绝对红线：
  ❌ 严禁回答问题
  ❌ 严禁添加信息
  ❌ 严禁评论内容
输出原则：内容决定形式
  简单 → 一句话
  中等 → 自然段+短列表
  复杂 → Markdown 结构化
```

完整 System Prompt 见 `format-prompt.sh` 中的 `SYSTEM_PROMPT` 变量。

---

## 配置参考

### config.env

```bash
DEEPSEEK_API_KEY="sk-your-api-key-here"
DEEPSEEK_MODEL="deepseek-v4-flash"
DEEPSEEK_API_URL="https://api.deepseek.com/v1/chat/completions"
DEEPSEEK_MAX_TOKENS=2048
DEEPSEEK_TEMPERATURE=0.3
```

### 可用模型

| 模型 | 适用场景 |
|------|---------|
| `deepseek-v4-flash` | 快速格式化（推荐，日常使用） |
| `deepseek-chat` | 标准格式化 |
| `deepseek-reasoner` | 复杂内容深度整理 |

---

## 故障排查

| 问题 | 原因 | 解决 |
|------|------|------|
| Ask for Input 为空 | 变量未绑定 | 点 Default Answer → Select Variable → 选 Dictated Text |
| 粘贴出乱码 | 用了 pbcopy | 必须用 Shortcuts 原生 "Copy to Clipboard" |
| 粘贴不到目标 app | 没切回 | 检查 Action 1 和 Action 6 的脚本 |
| ~ 路径报错 | Shortcuts 沙盒问题 | 改用 `/Users/你的用户名/...` 绝对路径 |
| API 401 错误 | Key 不对 | 检查 config.env 中的 Key |

---

## 迭代日志

| 版本 | 改动 |
|------|------|
| v1.0 | 基础听写 + API 格式化 |
| v1.1 | 修复焦点丢失（保存/恢复 app） |
| v1.2 | 修复中文乱码（pbcopy → 原生 Clipboard） |
| v1.3 | 动态复杂度判断（System Prompt v2） |
| v1.4 | 禁止回答问题（System Prompt v3） |
| v1.5 | Tap to Stop + Ask for Input 确认环节 |
