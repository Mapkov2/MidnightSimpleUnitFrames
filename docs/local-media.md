# Local images, borders and fonts in MSUF 8.0

## Use a local texture directly

1. Close WoW. Put a trusted, WoW-compatible image in its own folder, for example `Interface\AddOns\My Art\Blue Sea.tga`. Restart WoW after adding files.
2. Open a texture list in MSUF or Suite. Click **Path** to edit the current path, or paste it into the search box. You can paste a full Windows path copied from Explorer. Only the part starting at `Interface` is saved.
3. Press **Enter** or click the filename. **Esc** cancels. Choose another texture or the default to switch back. For frame outlines, choose **Texture** for a flat image or **Border** for an eight-part edge file.

A direct path needs no media pack. Profiles store the path alone. The same file must exist on each computer. The addon cannot check file size, image contents or malware. If the image is missing, verify the filename and restart WoW.

## Optional media pack

A personal pack lives in its own folder next to MSUF. Updating MSUF leaves your artwork in place. The pack contains a short list of media names and the converted assets. No Lua runs from the pack.

## Build a pack

1. Save [local_media.py](../tools/local_media.py) from this repository in a clean folder outside WoW. Use Python 3.12 or newer with Tk. On Windows, install the packages once from PowerShell in that folder.

   ```powershell
   py -3 -m pip install --upgrade Pillow simplejpeg fonttools opentype-sanitizer
   py -3 local_media.py
   ```

   On other systems use `python3` and install ClamAV with current signatures. The converter needs access to `clamscan` on PATH.
2. Select all the images, borders and fonts you want to keep. Choose a new ZIP filename. A single invalid file stops the build. Fix that file and select the collection again.
3. Close WoW completely. Extract the generated folder under your client's `Interface/AddOns`. The result should contain `Interface/AddOns/MSUF_LocalMedia/MSUF_LocalMedia.toc`. Keep your originals outside the game.
4. Start WoW and make sure **MSUF Local Media** is enabled. In **All frames**, choose **Texture** or **Font**, then look for **MSUF Local -** followed by the filename. A full restart is also needed when adding new files.

For example, `Dawn.png` becomes **MSUF Local - Dawn**. To use it as an image on a single frame, enable a texture layer for that frame, pick it from **Texture**, and choose the original source colors. Adjust the layer's width and height to match the photo. Bar colors, masks and blend modes can tint or crop the result.

The same choices appear in the existing SharedMedia pickers for health, power, backgrounds, absorbs, castbars, aura bars, frame outlines and compatible Suite controls. Use the Font picker for frame text or the menu font picker for the menu. A purpose-built edge strip appears under border styles, including the Suite action bar border. Fixed artwork, built-in masks, game atlases and 3D portraits have their own rendering rules.

## Input rules

- Use 1–32 different names. Each can have up to 32 ASCII letters, digits, spaces, underscores or hyphens. Start with a letter or digit and omit trailing spaces. Names must be unique even if the extensions or capitalization differ.
- Choose single-frame PNG, JPEG, TGA or supported BLP2 images, up to 8 MiB each, 4096 pixels per side and 12,582,912 pixels in total per image. The importer decodes the image, strips metadata and writes an uncompressed 32-bit TGA with power-of-two dimensions up to 1024 × 1024. Each axis is resized independently to suit WoW's texture controls. Export paletted BLP2 files with alpha and 16-bit PNGs that use a transparent color key as 8-bit RGBA PNG first.
- JPEG conversion uses [simplejpeg](https://pypi.org/project/simplejpeg/) in strict mode to catch incomplete image data. Embedded ICC color profiles are converted to sRGB. If your profile cannot be read, export the original as an sRGB image and try again. A successful decode cannot detect every possible change to a picture.
- For a border use a name like `Brass.border.png` and a horizontal strip of eight square tiles in WoW edge-file order. Each tile is resized separately to 32 × 32.
- Choose a static TTF or CFF-based OTF face with printable ASCII glyphs, up to 4 MiB before and after OpenType Sanitizer. Extra language flags depend on sample glyphs in the sanitized font. Check the actual characters you use in the preview.
- Each file counts at the larger of its input and output sizes toward a 32 MiB pack limit. Use a smaller input or fewer images if you reach the limit.

You can also build from a command line.

```powershell
py -3 local_media.py Dawn.png Brass.border.png Oak.ttf -o MyMedia.zip
```

## Trust and removal

Use trusted originals, keep your antivirus and converters updated, and build your own pack. The importer calls the Windows antimalware interface or ClamAV on the source bytes and the converted result. Scanner errors and rejected files stop the build. The Windows result depends on the active provider and its policies. A successful response cannot prove that a provider is active or that a file is harmless. The converter has no upload step. Your antivirus has its own cloud and sample submission settings.

WoW addons cannot inspect the file bytes. MSUF checks the media list when the pack loads. It cannot verify files changed afterwards, missing files inside an incomplete installation, arbitrary manual paths or media supplied by other addons. Never install a stranger's addon for an image.

Profiles carry media selections. Keep the same names on another computer and install the pack there separately. To update a pack, build the complete replacement first, close WoW and move the old folder to a backup outside AddOns before extracting the new one. To stop using a pack, reselect the defaults and disable the pack. An absent pack gives no local options at startup.
