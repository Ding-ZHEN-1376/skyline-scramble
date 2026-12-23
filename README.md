# 天台乱斗！ · Skyline Scramble

**第二版 · 双层校园**。在天台和教学楼之间追逐，利用教室拐角甩开对手，抢到强化徽章后再绕路回来。把人丢进垃圾桶能争取喘息的时间，撞破外侧护栏才能把对手扔出楼外。最后留在校舍的人获胜。

| 选手与对手数量 | 天台五人乱斗 |
| :---: | :---: |
| ![十个可选席位和编号拳击机器人](docs/select.png) | ![带有 1P 标记的玩家和四名 AI 对手](docs/arena.png) |
| ![从天台进入楼梯](docs/stairs.png) | ![教学楼的主题教室和十字走廊](docs/classroom.png) |

**公开版使用程序生成的拳击机器人。** 十个席位各有配色与编号，共用一套骨架动作。仓库含完整的场景、战斗逻辑、菜单和合成音频，无需下载第三方角色资源。

## 运行

1. 使用 Git 克隆本仓库，或通过 GitHub 的 **Code → Download ZIP** 下载并解压。
2. 在 [Godot 4.7](https://godotengine.org/download/archive/4.7-stable/) 标准版中导入 [game/project.godot](game/project.godot)。首次打开时等待音频和图标导入完毕。
3. 按 **F5**。第一次推荐选择 **开始游戏 → 木桩训练**。走近木桩按 **E**，移动鼠标观察投掷轨迹，再按 **E** 抛出。

也可以在已配置 Godot 命令行的环境中运行。

```sh
git clone https://github.com/Ding-ZHEN-1376/skyline-scramble.git
cd skyline-scramble
godot --headless --editor --path game --import --quit
godot --path game
```

## 玩法

- **人机乱斗**可选 1 至 4 名 AI。普通三连拳全部命中约累积 60% 失衡，失衡后会倒地，起身有短暂保护。45 秒后击退增强，小地图显示同层对手。80 秒起，外围护栏分四批脱落。
- **木桩训练**显示连击、命中次数与击退速度。木桩出界后自动回场。
- **玩家对战**入口已预留，联机功能尚未开放。

| 按键 | 动作 |
| --- | --- |
| WASD、移动鼠标、滚轮 | 移动、旋转视角、调整镜头距离 |
| 鼠标左键、右键 | 按住左键连续出拳，右键踢击 |
| 空格、空中右键 | 跳跃、飞踢 |
| Shift + 方向 | 冲撞 |
| E、移动鼠标、再次按 E | 抓举对手或道具、瞄准、投掷 |
| 抓人后按右键 | 将对手摔到地上，延长倒地时间 |
| R | 重置训练场 |
| Esc、F11 | 暂停或返回、切换全屏 |

### 校园路线与道具

- 天台左右各有一座楼梯，从地面箭头指向的宽口进出。下层的十字走廊连通科学、美术、音乐、阅览四间教室。小地图上黄色箭头是自己，青色箭头是楼梯，红色边线是缺口。
- 外围每段护栏有五格耐久。贴近踢击、冲撞或把人投向护栏都能造成损坏。正面重投通常扣两格，撞破时仍会拦住目标，下一次才能从缺口出局。投向课桌可以撞散桌椅，投进垃圾桶会短暂困住对手。
- 重书包飞得近，打中后击退更强。气压罐撞击或着地会震开附近角色，小心波及自己。篮球和招财猫也能抓举和投掷。
- 走近菱形徽章自动拾取。「速」加快移动，「力」增强击退，「盾」抵抗失衡和击退。每次强化持续 10 秒，新效果覆盖旧效果，同一地点每 18 秒刷新。

## 开发与测试

游戏从 [main.gd](game/main.gd) 启动。[战斗与 AI](game/play/round.gd) 和[场地建模](game/arena/rooftop.gd) 共用[楼层布局](game/arena/layout.gd)。也可分别修改[平衡数值](game/play/balance.gd)、[寻路](game/play/campus.gd)、[人物动作](game/avatars/avatar.gd)、[菜单与 HUD](game/ui/interface.gd) 和[音频合成](art/audio/synthesize.py)。运行游戏无需安装 Blender 或 Python。

使用 PowerShell 7 在仓库根目录运行测试。Windows 下建议把 `-Godot` 指向 Godot 的控制台程序。也可以设置 `GODOT` 环境变量。

```powershell
./checks/verify.ps1 -Godot 'C:\Godot\Godot_v4.7-stable_win64_console.exe' -Render
```

- 省略 `-Render` 可只做资源导入和无窗口规则测试。加上它会检查菜单、选角、对局、暂停、结算、训练和投掷，并将截图写入 `shots/`。
- 要在 Windows 导出，将匹配 Godot 4.7 的官方导出模板 `windows_release_x86_64.exe` 放入 `checks/`，在上面的命令后追加 `-Export`。脚本会生成并检查根目录的 `天台乱斗.exe`。建议在全新克隆中导出，以免覆盖本机已有的同名文件。

## 模型署名与使用范围

本机测试曾使用 **sdn1111** 在模之屋发布的[《AI娘人物模型全家桶》](https://www.aplaybox.com/details/model/3uR3BbUTlkUW)，按作品页要求标注哔哩哔哩 [@hihihihi202](https://space.bilibili.com/3546568969947566)。相关形象及改编署名包括 [ApprenTice](https://space.bilibili.com/634972797)、[ZipZipPipe](https://space.bilibili.com/4168597) 的[《大 AI 与小 AI 们》](https://www.bilibili.com/video/BV1tE9XBbErS/)、上善无形和豆包官方头像。

**作品页限制模型仅用于视频制作，并禁止商用。** 尚未确认游戏用途授权，仓库不含合集模型、贴图、相关游戏包或含模型的截图。十个版本的来源、原作者声明、适配记录及部分素材的 CC BY-NC-SA 4.0 条款见[完整借物表](素材说明.md)。相关品牌与角色归各自权利人所有，本项目与相关厂商无官方关联。

使用 [Godot Engine](https://godotengine.org/license/) 开发。
