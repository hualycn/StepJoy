# StepJoy Apple 2.1 审核回复文稿（英文，可直接复制提交）

> 用途：粘贴到 App Store Connect 两处 —— ① App Review Information 的 Notes（备注） ② 审核回复框。
> 依据：已核实代码 —— 无账号、无内购、无 UGC、无网络请求、无第三方 SDK；唯一外部数据源为 Apple HealthKit（仅本地读取步数与距离）。

---

## 一、英文回复正文（复制以下全部内容）

```
Reply to App Review – Guideline 2.1 Information Needed

#1 Screen Recording

A screen recording captured on a physical iPhone running the latest stable iOS version is provided. The recording begins with launching the app and demonstrates the typical user flow:

1. App launch (tap the app icon).
2. HealthKit authorization prompt — allowing access to Step Count and Walking + Running Distance.
3. Home screen: overall progress ring, today's steps and walking distance, and the user's current progress on the selected route.
4. Switching to a different route.
5. The route's node timeline, showing reached / current / upcoming landmark nodes.

Please note that StepJoy does not include account registration, login, or account deletion flows, does not support user-generated content, and contains no paid content or in-app purchases, so there are no such flows to include in the recording.

Video: [paste your screen recording link here, or attach the video file]

#2 App Purpose and Target Audience

StepJoy is a walking-motivation app. It reads the user's step count and walking/running distance from Apple HealthKit and maps the accumulated distance onto 15 real-world routes across China (for example the Great Wall, the Li River, Qinghai Lake, and the 318 Sichuan–Tibet Highway). Each route is divided into real landmark nodes; as the user walks, they advance along the route and light up the landmarks one by one, turning everyday walking into a visible "virtual journey."

Target audience: casual walkers and everyday users who want more motivation to walk, and who enjoy a light, cute, and gamified experience.

Problem it solves: lack of long-term walking motivation.

Value it provides: every daily step becomes tangible progress on a real route, with clear visual feedback (overall progress ring, current segment progress bar, node celebrations), and 15 selectable routes of different difficulty levels with independently saved progress.

#3 Setup and Access Instructions

No account is required, and no login credentials or sample files are needed. To use the app:

1. Install and launch StepJoy.
2. Tap "Allow" on the HealthKit authorization prompt (only step count and walking/running distance are requested).
3. Choose a route from the route list.
4. Walk as usual — the app automatically advances the user's position along the selected route based on HealthKit data.

All core features are accessible immediately after HealthKit authorization.

#4 External Services

StepJoy does not use any third-party services, SDKs, data providers, payment processors, or AI services. The only system capability used is Apple HealthKit, for reading the user's step count and walking/running distance.

All data is processed and stored locally on the device (SwiftData). No data is uploaded to any server; there are no analytics, no ads, and no tracking.

#5 Regional Differences

The app functions consistently in all available regions with no regional differences. The route content features well-known routes in China, but the app itself is available and behaves the same way in every App Store region.

#6 Regulated Industry / Protected Material

StepJoy does not operate in a highly regulated industry and does not contain protected third-party material. All routes are real-world geographic routes (public factual information), and all artwork and illustrations are original to this app. HealthKit data is used only locally and never leaves the user's device.
```

---

## 二、提交操作步骤

1. **录屏**：真机（iPhone）、最新正式版 iOS（不要 beta），从点击 App 图标开始录，按上面 #1 的流程走一遍；健康授权弹窗要在录屏中点「允许」。录屏可在审核回复框直接作为附件上传，或放公开可访问的直链（如 OSS/COS 公开链接）并在回复中写明。
2. **备注栏**：App Store Connect → 对应 App → 版本页 → **App Review Information（App 审核信息）** → **Notes（备注）** 粘贴英文正文。
3. **回复框**：打开审核回复（Reply to App Review），粘贴相同内容，附上录屏链接或视频附件。
4. **提交**：点击提交回复，状态变为等待审核员复核，**无需重新上传构建**。

## 三、避坑清单

- 录屏必须真机 + 最新正式版 iOS；模拟器录屏易被驳回。
- 无账号系统 → 无需演示账号，但要在回复中写明「不适用」，避免审核员误判。
- 截图展示真实功能页（首页进度环、线路、节点时间线），不要只是启动页/登录页。
- HealthKit 用途描述与代码一致（当前版本仅读取、不写入），回复口径保持一致。

---

## 四、1.1.0 版本补充说明（提交前追加到 Notes）

1.1.0 新增「同行小伙伴」，为避免审核员误判，提交时在 Notes 末尾补一段：

```
What's new in 1.1.0

This update adds an optional "walking companion" feature. The user can pick one of
two built-in virtual characters. The companion advances along the same route based
either on a fixed daily step goal, or on the user's own step count from the previous
day (read from HealthKit). A local travel diary and a few local notifications
(companion overtakes you / reaches a landmark / route completed) are generated from
that progress.

Please note: the companion is a purely local, offline visualization. There is still
no account system, no user-generated content, no network access, no third-party SDK,
no advertising and no in-app purchase. Health data continues to be read on-device
only and is never uploaded.
```
