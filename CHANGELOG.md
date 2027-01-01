# Changelog

## [1.3.2](https://github.com/aranlucas/twin-bore/compare/v1.3.1...v1.3.2) (2027-01-01)


### Bug Fixes

* **co-op:** cancel pending assist inputs on pause ([#38](https://github.com/aranlucas/twin-bore/issues/38)) ([7e06e2d](https://github.com/aranlucas/twin-bore/commit/7e06e2d1487c72f9368079c840266a27463f51fe))
* **co-op:** keep menu presses from reaching the rigs and save before the descent ([#42](https://github.com/aranlucas/twin-bore/issues/42)) ([bd6e32d](https://github.com/aranlucas/twin-bore/commit/bd6e32d5e90f298a338118b6e87e1072010b9e5e))

## [1.3.1](https://github.com/aranlucas/twin-bore/compare/v1.3.0...v1.3.1) (2026-12-26)


### Bug Fixes

* track the files a Godot import writes ([#31](https://github.com/aranlucas/twin-bore/issues/31)) ([c75a636](https://github.com/aranlucas/twin-bore/commit/c75a636f3ffc3f03b6d61e20ced0a5cbe102c79a))


### Performance Improvements

* **quarry:** fix the first-drive freeze and batch the scenery ([#35](https://github.com/aranlucas/twin-bore/issues/35)) ([4706146](https://github.com/aranlucas/twin-bore/commit/4706146f42bb02f1b396c13d00a74d85dd425ae6))

## [1.3.0](https://github.com/aranlucas/twin-bore/compare/v1.2.0...v1.3.0) (2026-12-23)


### Features

* **quarry:** add solo 3D quarry campaign ([#26](https://github.com/aranlucas/twin-bore/issues/26)) ([55a974d](https://github.com/aranlucas/twin-bore/commit/55a974deddc3a61e917d63d842c55f2d1e6c7c56))
* vein streaks, full-hold swaps and a cash-in tally ([#23](https://github.com/aranlucas/twin-bore/issues/23)) ([5141316](https://github.com/aranlucas/twin-bore/commit/514131688a4d2e14305f37efc22fec3650926a7d))

## [1.2.0](https://github.com/aranlucas/twin-bore/compare/v1.1.0...v1.2.0) (2026-12-12)


### Features

* show partner condition and lift tradeoffs on both HUDs ([#17](https://github.com/aranlucas/twin-bore/issues/17)) ([159d747](https://github.com/aranlucas/twin-bore/commit/159d7470f00cdc0f5a3d8df8d737829116141565))


### Bug Fixes

* keep Continue from triggering a rig action ([#22](https://github.com/aranlucas/twin-bore/issues/22)) ([4dc8cb7](https://github.com/aranlucas/twin-bore/commit/4dc8cb7ecbb372927a3cafdddc19390796cfade7))
* refresh lift and depot status on landing and departure ([#19](https://github.com/aranlucas/twin-bore/issues/19)) ([9e6c65f](https://github.com/aranlucas/twin-bore/commit/9e6c65f66186c3fd25b851a14497cfa0cbd56c9d))

## [1.1.0](https://github.com/aranlucas/twin-bore/compare/v1.0.0...v1.1.0) (2026-12-11)


### Features

* add a pause menu, synthesized sound and drilling feedback ([#14](https://github.com/aranlucas/twin-bore/issues/14)) ([0647a6e](https://github.com/aranlucas/twin-bore/commit/0647a6ed747a29a519ed393d9ba4e5f8f315a9df))
* bring Twin Bore to 3D with three playable mining seams ([#16](https://github.com/aranlucas/twin-bore/issues/16)) ([40f8b86](https://github.com/aranlucas/twin-bore/commit/40f8b869ca5c2b7ea0e990c6335f6d5b0ff2e292))
* update to Godot 4.8 RC 2 ([#12](https://github.com/aranlucas/twin-bore/issues/12)) ([df21fd9](https://github.com/aranlucas/twin-bore/commit/df21fd91226046fe12648222bd8794a02ef7d05b))

## 1.0.0 (2026-12-02)


### Features

* **economy:** anchor bonus for splitting up, and a tow fee that scales ([9465410](https://github.com/aranlucas/twin-bore/commit/946541017a85f1cff9e22d137ab536a1fa8cd3cc))
* **economy:** pay an anchor bonus when the partner holds deep ([2d1383e](https://github.com/aranlucas/twin-bore/commit/2d1383e09d613017438a74da61731c4c677cb3da))
* **game:** add Hollow progression and Warden finale ([279dd2f](https://github.com/aranlucas/twin-bore/commit/279dd2fec644240be8315f16e55708855f04ba6f))
* **game:** add the Hollow, the Warden finale and a graphics pass ([c78b1b0](https://github.com/aranlucas/twin-bore/commit/c78b1b03255b144b511dce43e91dff54a1aec0c4))
* **graphics:** add tunnel shadows, feathered headlamps and drifting dust ([3469258](https://github.com/aranlucas/twin-bore/commit/3469258b9b1d4ac099eb9443822da2a0e7c1d722))
* **icon:** replace the blank launcher icon with twin drills ([e8459e4](https://github.com/aranlucas/twin-bore/commit/e8459e4d8ff3ae773a37e8272049440d3ea193b6))
* **icon:** replace the blank launcher icon with twin drills ([3509db5](https://github.com/aranlucas/twin-bore/commit/3509db5a46bfcdf3a6124f26cb4b5d9ca467e3e0))
* **render:** smooth motion on high-refresh screens with physics interpolation ([08979bc](https://github.com/aranlucas/twin-bore/commit/08979bcac3a2358533029424290b9945c3e3ccae))
* **rig:** give the fuel tank a cylinder shape and keep it inside the tile ([4837845](https://github.com/aranlucas/twin-bore/commit/4837845a99e0046f7e10ce773b2ba7f849ac65ce))
* **rig:** redraw the rig so every upgrade level changes it ([5bad8f4](https://github.com/aranlucas/twin-bore/commit/5bad8f4b68800a15119de6b3eda8b95d987d6799))
* **rig:** redraw the rig so every upgrade level changes it ([90fdcc6](https://github.com/aranlucas/twin-bore/commit/90fdcc63eb2092b350d335b159d4ee9327c5d9ba))
* save and continue a run ([#7](https://github.com/aranlucas/twin-bore/issues/7)) ([641a8f3](https://github.com/aranlucas/twin-bore/commit/641a8f320623650658d49494c84e231d820376ed))


### Bug Fixes

* **export:** embed the game icon in the Windows .exe ([03339f8](https://github.com/aranlucas/twin-bore/commit/03339f856b1872a82d55c7ca31c40cfb8ed98d73))
* **export:** embed the game icon in the Windows .exe ([3bd254f](https://github.com/aranlucas/twin-bore/commit/3bd254fc9a064a5da26dadb7ce3c65aba46629a9))
* **render:** redraw the awake Warden every frame under interpolation ([3e0f588](https://github.com/aranlucas/twin-bore/commit/3e0f5880db9ec8eca249899598f34fe65b6710f3))


### Performance Improvements

* batch 2D drawing (1.6–2.9× faster frames) and apply strict lints ([24168bf](https://github.com/aranlucas/twin-bore/commit/24168bf082617ea9b66e0ecff7a42e4879b80998))
* **bench:** add frame-time benchmark scenarios ([0ff7b9d](https://github.com/aranlucas/twin-bore/commit/0ff7b9d54c7126bef1af0466a0f023cd566c6ba9))
* **render:** batch 2D drawing to cut draw calls 6-11x ([b6a3010](https://github.com/aranlucas/twin-bore/commit/b6a301025ca14b46ec7c5c00550d0d2a55233465))
