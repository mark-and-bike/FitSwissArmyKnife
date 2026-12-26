# FIT 裁剪兼容性排查

[Issue #1](https://github.com/mark-and-bike/FitSwissArmyKnife/issues/1) 记录了 iGPSPORT 上传报错和行者只能看到时间、里程的问题。旧版导出在本地即可复现字段丢失。两个平台的接收结果仍需使用原始故障文件验证。

## 旧版为什么会丢数据

基线为 main 的 7146d39。旧版按界面字段新建每条 Record，未复制坐标、踏频、温度、开发者字段等数据。它只读取 speed 和 altitude，部分设备仅写入 enhanced_speed 和 enhanced_altitude。导出还固定写入骑行和开发设备，丢失了计时事件，并将总经过时间直接当成计时时长。

对 Garmin Swift SDK 的 HrMesgTestActivity.fit 以首末采样点为界导出，结果如下。

| 项目 | 原文件 | 旧版 | 修复版 |
|---|---:|---:|---:|
| Record | 310 | 310 | 310 |
| 成对的经纬度 | 309 | 0 | 309 |
| 有速度的记录 | 310 | 0 | 310 |
| 有海拔的记录 | 310 | 0 | 310 |
| 踏频 | 310 | 0 | 310 |
| 温度 | 310 | 0 | 310 |
| Record 心率 | 84 | 84 | 309 |

原文件另有 114 条 HR 消息。修复版只用有时间依据的 HR 采样补齐缺失的 Record 心率，同秒多次测量取平均，不覆盖原有心率，不延用前一秒的读数。独立 HR 消息不再另行输出。

## 导出规则

- 按保留记录的实际时间确定首尾，包含两个端点。跳过无有效时间戳的记录并提示数量。只有一个时间点或整个区间都处于暂停状态时禁止导出。
- 使用原始 Record 索引保留轨迹、传感器和开发者字段。保留源设备标识及创建者信息、运动类型、区间内的换挡和骑姿事件。分享时可能包含位置和设备序列号。
- 同时提供增强值和范围内的传统速度、海拔值。SDK 21.192.0 会把传统字段自动展开到增强字段，单独存在传统字段时直接使用其原值，以避免二次取整。没有 GPS 时不虚构轨迹。
- 里程从首个有效值归零。按起停事件重建计时时长，按首末时间计算经过时长。输出一个 Lap、一个 Session 和一个 Activity，包含计时、运动类型和可计算的统计。平均速度优先用分段里程除以计时时长，其他传感器均值按有效记录计算。智能采样和秒级时间戳可能使结果与码表原始汇总有差异。
- 针对单项运动裁剪。多圈合并为一圈，跨多个 Session 的区间不导出。未完整复制原始文件中的所有设备、私有消息和整场统计。仅有汇总、没有 Record 的数据无法恢复成曲线。SDK 不支持的压缩时间戳会显示明确错误。

## 实测结果

每份样本按记录序号选取 20% 至 80% 的闭区间。用 FITSwiftSDK 21.192.0 和独立的 fitdecode 0.11.0 回读。核对文件 CRC、记录数量、时间边界、坐标、速度、海拔、踏频、功率、原有心率、温度、累计里程、计时及分段汇总。以下均为裁剪后的结果。

| 公开样本 | 记录 | GPS 点 | 经过秒数 | 计时秒数 | 里程（米） |
|---|---:|---:|---:|---:|---:|
| Garmin Edge 500 | 6,412 | 6,409 | 8,143 | 6,382 | 58,510.77 |
| Garmin Edge 810 + Vector | 2,821 | 2,821 | 2,820 | 2,820 | 25,982.04 |
| Garmin Edge 820 | 10 | 10 | 50 | 50 | 347.71 |
| WithGearChangeData | 1,189 | 0 | 1,188 | 1,188 | 7,156.13 |
| ActivityDevFields | 2,161 | 2,161 | 2,160 | 2,160 | 2,160.00 |
| HrmPluginTestActivity | 187 | 0 | 186 | 186 | 26.09 |
| HrMesgTestActivity | 187 | 187 | 186 | 186 | 26.09 |

样本来自 [fitdecode](https://github.com/polyvertex/fitdecode/tree/master/tests/files)、[Garmin Python SDK](https://github.com/garmin/fit-python-sdk/tree/main/tests/fits) 和 [Garmin Swift SDK](https://github.com/garmin/fit-swift-sdk/tree/6999a67f9fdef9810495442c2ba9b586b100ac31/Tests/FITSwiftSDKTests/TestData)。示例参考 [Garmin 活动文件编码测试](https://github.com/garmin/fit-swift-sdk/blob/6999a67f9fdef9810495442c2ba9b586b100ac31/Tests/FITSwiftSDKTests/Examples/ActivityEncodeTests.swift)。

## 本地复测

在项目根目录执行以下命令。首条命令使用合成数据，第二条额外读取指定目录内的真实单项活动 FIT 文件，在内存中裁剪和回读，不改写或上传原件。

```sh
swift test
FIT_SAMPLE_DIR="/path/to/activities" swift test
```

合成文件只使用 iGPSPORT 厂商编号测试元数据保留，不能替代真实码表文件。验证平台时应使用同一份原件分别生成新旧裁剪文件，记录平台的具体报错和缺失项。已由旧版丢弃的字段需要从原文件重新导出。
