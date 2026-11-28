# AzurLua-Vehicles

**载具 · 本地试用** · `vehicle.local` **0.1.0**

Author: **horizon8964** · [MIT](LICENSE) · Windows x64

This optional mod is maintained separately from [AzurLua](https://github.com/horizon8964/AzurLua). It uses the game's native local mount API and existing local models. It does not grant permanent account ownership.

## 安装与使用

1. Install [AzurLua 0.2.14 or later](https://github.com/horizon8964/AzurLua/releases/latest) for the vehicle selection UI.
2. Download `vehicle.local-0.1.0.zip` from this repository's [Releases](https://github.com/horizon8964/AzurLua-Vehicles/releases/latest), import it with **导入 Lua 模组**, then enable it. Imports start disabled.
3. Start the game through the official launcher and enter the open world.
4. Select **载具 · 本地试用 → 模组配置**, choose a vehicle and click **骑乘选中载具**. If already riding a normal vehicle, dismount first.
5. Use the game's normal movement/flight controls. Press **T** to dismount, or click **下车／还原**. Disabling the mod also restores the player controller.

T only handles this module's local mount. Focus changes, a held key, chat input and Ctrl/Alt/Shift combinations are filtered. Saving a selection or restarting the game does not automatically summon a vehicle. Models must already be local; the mod checks again before riding and does not download resources.

The current client catalog contains 16 local vehicle models. 神辉圣蒜鸟 and 砂糖面团号 were tested in game, including the vehicle controls and the corrected T dismount flow. Other vehicles and other client versions require individual validation. Standard mounts and another mod's local mount controller are preserved.

## Tests and source

Build the separate AzurLua loader source, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\test.ps1 -LoaderRoot ..\AzurLua
python tools/package.py --output release
```

Tests cover loading gates, no stale commands, resource availability, native invocation, restoration ownership, partial failure, per-frame T handling, focus/chat filtering, switching and disable. No game models, textures, binaries, private configuration or runtime logs are distributed.
