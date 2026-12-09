# Pixel Studio

Draw and animate pixel art inside the Godot editor. Pixel Studio adds a dedicated workspace for editing sprites, slicing sprite sheets, and putting animations into a scene.

![Pixel Studio with a three-frame lantern animation](media/editor.png)

- Draw with a pencil, eraser, fill tool, or pixel-perfect strokes. Edit selections, use onion skinning, and save project palettes.
- Import a PNG as a single image or pick frames from a sprite sheet with a live preview and Auto Slice.
- Export PNGs and animated GIFs at a chosen scale. Export an `AnimatedSprite2D` scene, add a sprite to the open scene, or replace frames on a selected sprite.

## Install

1. Download [Pixel Studio 0.13.1](https://raw.githubusercontent.com/ZackyDoo/PixelStudio/main/downloads/Pixel-Studio-0.13.1-addon.zip) and extract it into your Godot project. Check that the plugin configuration is at `res://addons/pixel_studio/plugin.cfg`.
2. Enable **Pixel Studio** under **Project → Project Settings → Plugins**.
3. Select **Pixel Studio** in the editor's main screen tabs.

The source repository also contains a sample project. To try it separately, open `project.godot` in Godot. See the [manual](media/manual.md) for controls, exports, and sample files.

The addon targets Godot 4.7. This release was tested on Godot 4.7.1 for Windows. Pixel Studio is an independent addon.

## License

[MIT](LICENSE).
