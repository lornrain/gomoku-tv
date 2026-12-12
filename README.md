# 五子棋 TV 版（Gomoku TV）

面向 Android TV 的五子棋游戏，用**电视遥控器**操作。为 TCL 75T7G Max（`tcl_mt5879_cn`，Android 11 / SDK 30，`armeabi-v7a`）开发并实测。

## 功能

- 15×15 标准棋盘，深色 macOS 风格配色，远距离可读的大字号
- **遥控器操作**：方向键移动光标 → OK 落子 → 返回悔棋 → 菜单切换难度
- **AI 对战**：三档难度（入门 / 普通 / 困难），攻防权重不同
- **落子音效**：黑子低沉「嗒」、白子清脆「叮」，原生层代码合成，无音频文件
- **判胜礼花**：五连后彩色粒子礼花 + 胜利音效
- **悔棋**：对局中按「返回」退回玩家上一手 + AI 应手

## 按键映射

| 遥控键 | 作用 |
|---|---|
| 方向键 | 移动光标 |
| OK / 确认 | 落子（结束后=新局） |
| 返回 | 对局中=悔棋，结束后=新局 |
| 菜单 | 循环切换难度 |

## 技术要点

- Flutter 3.50 / Dart 3.14，`flutter build apk --release --split-per-abi`
- **按键走 `RawKeyboard` 全局监听**，不依赖 Widget 焦点——电视上 `Focus` 方案实测会丢焦点导致按键失灵
- 方向键 **90ms 去抖**：Android 长按连发 Down 事件，不去抖会"跳行"
- 判胜用独立的 `_formsLine`（四方向计数），**不能复用 `wouldWin`**——后者要求落点为空，落子后永远返回 false
- 音效用 `AudioTrack` 播放代码合成的 PCM（黑/白/胜利三种），不引入任何音频资源或第三方插件
- 返回键在 `MainActivity.onBackPressed()` 留空，避免系统直接 finish Activity

## 构建

```bash
flutter pub get
flutter test                 # 18 个用例：胜负判定、走子规则、AI、难度
flutter build apk --release --split-per-abi
# 产物：build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk
```

国内网络建议：
- `PUB_HOSTED_URL=https://pub.flutter-io.cn`
- `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`
- gradle 发行包走 `https://mirrors.cloud.tencent.com/gradle/`
- maven 仓库加阿里云镜像（`maven.aliyun.com/repository/{google,public,gradle-plugin}`）

## 安装到电视

TCL 系电视 `adb install` 会报 `INSTALL_FAILED_VERIFICATION_FAILURE`，需临时禁用系统安装器：

```bash
adb shell pm disable-user --user 0 com.android.packageinstaller
adb install -r -t app-armeabi-v7a-release.apk
adb shell pm enable --user 0 com.android.packageinstaller   # 务必恢复
```

## 许可

MIT
