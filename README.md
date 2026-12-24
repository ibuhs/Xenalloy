# Xenalloy

An Xbox 360 graphics renderer for Apple's Metal, packaged as a driver for native iPhone and Mac ports made with the [ReXGlue SDK](https://github.com/rexglue/rexglue-sdk).

**Xenalloy is based on [XeniOS](https://github.com/xenios-jp/XeniOS), which is based on [Xenia](https://github.com/xenia-project/xenia).** Nearly all of the renderer is their work: Xenalloy takes the renderer of one XeniOS version, changes about 600 lines of it and adds the driver that lets a port use it without an emulator. It is a separate project; please do not report its problems to them.

It uses Metal through metal-cpp. It is not a Metal 4 renderer.

## What is different from XeniOS

The changes to the renderer are listed in [changes.patch](changes.patch), against the commit in [XENIOS_COMMIT](XENIOS_COMMIT):

- **Less memory after building a large shader store.** Pipelines built before the game starts are saved to the archive in parts, released and loaded again from their file.
- **Fewer waits for new shaders.** When a draw already has a pipeline it can use, the more exact one is built behind it.
- **Tiled scenes drawn once.** Many games draw the screen in two or three strips and send the whole scene for each. XeniOS can draw such a scene once, but gave up on games whose lights have scissor rectangles of their own, such as Unreal Engine 3's. Xenalloy joins the pieces of those rectangles again. `strip_merge_scissors`, on by default.
- **Less waiting between render passes.** What a pass reads is tied to the shader stage that reads it, so its vertex work can start before the pass before it has finished. `metal_stage_dependencies`, on by default.
- **Occlusion queries no longer order the passes.** The buffer they count into needs no order between passes on recent GPUs. `metal_untracked_queries`, on by default.
- **40 pictures a second.** `RexMetalSetTitlePace(40)` runs the console's display clock at 40 a second and shows each picture for 25 ms on a 120 Hz screen, for games that can go above their 30.
- **No long pause in a first start.** The programs that copy finished pictures out of the console's video memory are built together with the stored shaders. Before, a game could stand still for seconds while it loaded, waiting for one of them behind other builds.
- **`edram_ranges_from_scissor`**, off by default, for games that draw the screen in tiles and lose the lower one.

The driver in [driver/](driver) is new: it connects the renderer to ReXGlue, draws the app's overlays, pauses GPU work when an iPhone app leaves the foreground, reports GPU time and shader progress, and builds a game's recorded shaders before it starts. The headers in `driver/shim` stand in for the parts of the emulator the renderer expects.

## Measured

X-Men Origins: Wolverine on an iPhone Duo, 2026-12-22, about six minutes over the same scenes with each renderer. The figures are for the demanding stretches, with the GPU at least 40% busy. The game has a cap of 30 FPS.

| Renderer | Phone | Mean | Lowest | Longest frame |
|---|---|---|---|---|
| Xenalloy | hot throughout (level 2) | 29.8 FPS | 28.5 FPS | 204 ms, with new shaders being compiled |
| The older XeniOS renderer my ports use | warm, then hot (level 1 to 2) | 28.9 FPS | 24.9 FPS | 68 ms |

On a Mac version 0.1.0 and the older renderer took the same GPU time, 5.3 to 6.0 ms per frame. Xenalloy was steadier on the phone; it was not cooler. This is one game, in one session each.

### Version 0.2.0 against 0.1.0

Two recorded frames of the same game, replayed 80 times in each of four alternating runs per version on a Mac with Apple silicon, 2026-12-22. The median GPU time per frame fell from 6.8 to 5.6 ms (18%) and from 6.4 to 5.6 ms (14%). The pictures are identical, also for a third frame. In the game itself on the Mac, the GPU command thread took 18.1% of a core in place of 20.5% over the same 14 seconds. The phone figures in the table above are for 0.1.0.

One session of each version on an iPhone Duo, 2026-12-22, ten minutes each, without the menus, films and time in the background (about eight minutes of play):

| Version | Phone | Mean | Lowest | Longest frame | GPU busy, mean and highest |
|---|---|---|---|---|---|
| 0.2.0 | cool, then warm (level 0 to 1) | 30.0 FPS | 29.7 FPS | 127 ms, with new shaders being compiled | 51%, 71% |
| 0.1.0 | warm, then hot (level 1 to 2) | 29.7 FPS | 26.8 FPS | 263 ms, with new shaders being compiled | 58%, 81% |

The two sessions were played freely, so the scenes are not the same, and the 0.1.0 session began by building all shaders (15 seconds), which the other did not need. The phone figures show the direction; the replayed frames above are the like-for-like comparison.

### Grand Theft Auto V at 40 and 60

One session on an iPhone Duo, 2026-12-23, four minutes with loading, cool then warm (level 0 to 1), with Xenalloy. At the 40 setting, the 17 windows of 300 pictures with the GPU at least 75% busy averaged 34.6 FPS (29.8 to 38.9, GPU 85% busy), the 6 lighter ones 38.0. At the 60 setting it ran at 57.3 FPS at first and at 32.6 after 25 seconds. On a Mac, GPU time per picture was about the same as with the older renderer: no gain was shown for this game.

## Build

Needs a Mac with Apple silicon, Xcode, CMake, Ninja and Python 3, and ReXGlue 0.13.1: its macOS SDK and its source tree, for iOS with the runtime built in `out/ios-arm64`.

```sh
./fetch.sh                 # XeniOS at the pinned commit with its libraries, about 2 GB
export REXGLUE_SDK=/path/to/rexglue-sdk
export REXGLUE_SOURCE=/path/to/rexglue-source
./build.sh mac             # out/mac/librexgpu-xenos-xenalloy.dylib
./build.sh ios             # out/ios/librexgpu-xenos-xenalloy.dylib (build mac first)
```

## Use

Put the library next to the other ReXGlue modules (on iOS in the app's `Frameworks`) and start the game with `--gpu.driver=xenalloy`. The name differs from the usual `metal` driver, so an app can carry both and choose at each start. [Xenith](https://github.com/ibuhs/Xenith) does that for X-Men Origins: Wolverine and Grand Theft Auto V.

An app that calls the driver's functions (`RexMetalSetPaused`, `RexMetalSetFillDisplay` and the others in [driver/metal_driver.mm](driver/metal_driver.mm)) finds them under the same names in this library.

| Environment variable | What it does |
|---|---|
| `REX_METAL_OPTIONS` | Renderer options, as `--name=value` separated by spaces |
| `REX_METAL_CACHE` | Folder for the shader cache |
| `REX_METAL_PREBUILD_SHADERS=1` | Build all recorded shaders before the game starts |
| `REX_METAL_PASS_TIMES=1` | Report GPU time per render pass |

## Folders

| Folder | Holds |
|---|---|
| `renderer/` | The renderer, with the changes made. `build.sh` copies it over the same files of the XeniOS tree |
| `driver/` | The ReXGlue driver and the stand-in headers |
| `licenses/` | Licenses of the libraries built into the result |

No game files, game shaders or keys are in this repository.

## License

BSD 3-Clause, the license of XeniOS and Xenia, with their copyright notice kept: see [LICENSE](LICENSE). The libraries built into the result have their own licenses, in [licenses/](licenses); `renderer/xenia/gpu/ucode.h` also carries an MIT notice.

Xbox and Xbox 360 are trademarks of Microsoft. This project is not connected to Microsoft, Apple, XeniOS or Xenia.
