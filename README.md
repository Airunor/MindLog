# 麦咯 MindLog MVP V1

这是一个不依赖构建工具的本地可运行原型，用来验证 PRD 中的核心闭环：

- 工作区管理
- 模块化记录
- 标签、类型、颜色、固定、复制、删除、拖拽排序
- Markdown Lite 文本输入
- 基于标签和关键词重叠的自动思维导图
- 完全本地运行

## 运行

直接用浏览器打开 `index.html`。

当前环境没有可用的 Flutter 命令，所以这个版本先用静态 Web 原型落地交互和核心逻辑。迁移到 Flutter 时，可以复用 `app.js` 里的数据结构和导图生成思路。

## 数据存储

原型使用 `localStorage`，键名为：

```text
mindlog.mvp.v1
```

正式 Flutter 版本建议切换为 SQLite。表结构见 `database/schema.sql`。

## MVP 下一步

1. 初始化 Flutter 工程。
2. 使用 `sqflite` 或 `drift` 接入 SQLite。
3. 将 Workspace / Module / Tag 抽成 repository 层。
4. 接入 `graphview` 或自绘 Canvas 实现导图。
5. 增加导入导出、本地备份和桌面端窗口适配。
