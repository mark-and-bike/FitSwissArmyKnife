# FIT瑞士军刀 - App图标替换指南

## 图标设计概念

为"FIT瑞士军刀"应用设计的图标应该体现其功能特性：一个用于解析FIT格式运动数据的多功能工具。以下是设计建议：

### 设计理念
- 结合瑞士军刀的多功能性与运动健康元素
- 使用运动相关符号，如跑步者、自行车、心率监测等
- 配色方案可考虑活力橙、深蓝或绿色，传达健康运动的感觉
- 图标应简洁明了，在小尺寸下依然清晰可辨

### 具体设计元素建议
- 在图标中央放置一个简化的瑞士军刀图形
- 围绕军刀添加运动轨迹线条或运动符号
- 可以加入类似心率波形或GPS轨迹线的细节
- 整体采用扁平化设计风格，符合iOS设计规范

## 所需图标文件

以下是要替换的全部图标文件（已按标准命名更新在Contents.json中）：

- AppIcon-20x20@1x.png (iPad, 1x)
- AppIcon-20x20@2x.png (iPhone/iPad, 2x)
- AppIcon-20x20@3x.png (iPhone, 3x)
- AppIcon-29x29@1x.png (iPad, 1x)
- AppIcon-29x29@2x.png (iPhone/iPad, 2x)
- AppIcon-29x29@3x.png (iPhone, 3x)
- AppIcon-40x40@1x.png (iPad, 1x)
- AppIcon-40x40@2x.png (iPhone/iPad, 2x)
- AppIcon-40x40@3x.png (iPhone, 3x)
- AppIcon-60x60@2x.png (iPhone, 2x)
- AppIcon-60x60@3x.png (iPhone, 3x)
- AppIcon-76x76@1x.png (iPad, 1x)
- AppIcon-76x76@2x.png (iPad, 2x)
- AppIcon-83.5x83.5@2x.png (iPad Pro, 2x)
- AppIcon-1024x1024@1x.png (App Store)

## 如何创建图标

### 方法一：使用专业设计软件
1. 使用Sketch、Figma、Photoshop或Illustrator创建1024x1024像素的设计
2. 确保图标在圆角矩形内，遵循Apple的图标设计规范
3. 保存为PNG格式，透明背景
4. 使用工具自动生成其他尺寸

### 方法二：在线图标生成器
1. 访问https://appicon.co 或类似服务
2. 上传您的1024x1024设计
3. 下载生成的所有尺寸

### 方法三：使用Xcode内置功能
1. 在Xcode中打开项目
2. 将1024x1024的图标拖拽到AppIcon资源槽中
3. Xcode会自动分配到正确的尺寸位置

## 注意事项
- 确保图标在不同背景下都有良好的可见性
- 不要在图标上添加过多细节，确保小尺寸下仍然清晰
- 避免使用纯白色或纯黑色，这不符合iOS图标风格
- 测试图标在不同设备上的显示效果