# FIT瑞士军刀

一个功能强大的 iOS 应用，用于解析、查看和分析 FIT 格式的运动数据文件。

[FIT 裁剪兼容性说明与回归测试](FIT-Compatibility.md)

## 📱 项目简介

FIT瑞士军刀是一款专为运动爱好者设计的 iOS 应用，提供完整的 FIT 文件解析、数据可视化和编辑功能。无论是骑行、跑步还是其他运动，你都可以通过这个应用深入了解自己的运动数据。

## ✨ 主要功能

### 1. FIT 文件导入
- 支持从文件应用、邮件或 AirDrop 导入 FIT 文件
- 自动解析文件内容，提取运动数据

### 2. 数据解析
使用 Garmin 官方 FIT Swift SDK 解析 FIT 文件，提取以下运动指标：
- **功率** (Power) - 瓦特 (W)
- **速度** (Speed) - 公里/小时 (km/h)
- **心率** (Heart Rate) - 每分钟心跳数 (bpm)
- **海拔** (Altitude) - 米 (m)
- **坡度** (Grade) - 百分比 (%)
- **踏频、里程、温度**（rpm、km、°C）
- **GPS** 有效点数，导出保留所选区间的原始坐标

### 3. 数据可视化
- 交互式时间线图表
- 支持切换不同指标查看
- 实时数据点展示

### 4. 时间线播放
- 播放/暂停控制
- 可调节播放速度（1x, 2x, 5x, 10x）
- 实时显示当前时间点的各项数据

### 5. 数据裁剪
- 设置开始和结束时间
- 快速裁剪按钮（+30秒、+1分钟、+5分钟、+10分钟）
- 实时预览裁剪后的数据点数量和时长

### 6. 导出功能
- 导出裁剪后的 FIT 文件
- 支持通过系统分享功能分享文件

## 🛠 技术栈

- **开发语言**: Swift
- **UI 框架**: SwiftUI
- **图表库**: Swift Charts
- **FIT 解析**: FITSwiftSDK (Garmin 官方 SDK, 版本 21.192.0)
- **并发模型**: Swift Concurrency (async/await, Actor)
- **当前 Xcode 工程部署目标**: iOS 26.2

## 📁 项目结构

```
FIT瑞士军刀/
├── FIT瑞士军刀/
│   ├── FIT____App.swift      # 应用入口
│   ├── ContentView.swift     # 主界面视图
│   ├── FitParser.swift        # FIT 文件解析器
│   ├── FitExporter.swift      # 裁剪后的 FIT 编码与汇总
│   └── WorkoutSession.swift   # 运动记录与区间选择
├── Assets.xcassets/          # 应用资源
└── readme.md                 # 图标替换指南
```

## 🔧 核心组件

### FitParser
- 使用 Actor 模式确保线程安全
- 异步解析 FIT 文件
- 将 FIT 数据转换为应用内的 `WorkoutSession` 和 `WorkoutPoint` 模型

### ContentView###ContentView
- 主界面视图
- 包含文件导入、数据展示、图表、时间线播放、裁剪和导出等功能模块

### 数据模型
- `WorkoutPoint`: 单个数据点，包含时间戳和各项运动指标- `WorkoutPoint`：单个数据点，包含时间戳和各项运动指标
- `WorkoutSession`: 完整的运动会话，包含文件名、开始/结束时间和所有数据点- `WorkoutSession`：完整的运动会话，包含文件名、开始/结束时间和所有数据点

## 📊 支持的数据类型

应用支持解析和显示以下 FIT 文件中的数据类型：
- 时间戳 (Timestamp)
- 功率 (Power)
- 速度 (Speed)
- 心率 (Heart Rate)
- 海拔 (Altitude)
- 坡度 (Grade)

## 🚀 使用说明

1. **导入文件**
   - 点击右上角的导入按钮
   - 选择 FIT 文件进行导入

2. **查看数据**
   - 导入后自动显示数据概览
   - 使用指标选择器切换查看不同指标
   - 在图表中查看数据趋势

3. **时间线播放**
   - 点击播放按钮开始播放
   - 使用速度菜单调整播放速度
   - 查看当前时间点的详细数据

4. **裁剪数据**
   - 设置开始和结束时间
   - 或使用快速裁剪按钮
   - 预览裁剪后的数据

5. **导出文件**
   - 裁剪完成后，点击导出按钮
   - 通过系统分享功能分享文件

## 🔒 线程安全

项目使用 Swift Concurrency 确保线程安全：
- `FitParser` 使用 Actor 模式
- `RecordCollector` 使用 `NSLock` 保护共享数据
- UI 更新在主线程执行

## 📝 开发说明

### 依赖管理
项目使用 Swift Package Manager 管理依赖：
- FITSwiftSDK: https://github.com/garmin/fit-swift-sdk.git

### 构建要求
- Xcode 14.0 或更高版本
- iOS 16.0+ 部署目标
- Swift 5.0+- Swift 5.0+  Swift 5.0+ - Swift 5.0+  Swift 5.0+ - Swift 5.0+ - Swift 5.0+ - Swift 5.0+  Swift 5.0+ - Swift 5.0+  Swift 5.0+ - Swift 5.0+  Swift 5.0+ - Swift 5.0+ - Swift 5.0+ - Swift 5.0+ 

## 📄 许可证

本项目仅供学习和个人使用。

## 👨‍💻 开发者

- 创建者: 陈建潮
- 创建日期: 2026年1月18日

## 🔮 未来计划

- [ ] 支持更多运动数据类型
- [ ] 数据统计分析功能
- [ ] 多文件对比功能
- [ ] 数据导出为其他格式（CSV, JSON）
- [ ] 深色模式优化
- [ ] iPad 适配优化

---

**FIT瑞士军刀** - 让运动数据触手可及 🏃‍♂️🚴‍♀️
