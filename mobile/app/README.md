# Sonelix

**Feel every beat.** Sonelix is QubnexLab's independent mobile fork of
[ytm-rs](https://github.com/grapedjuice/ytm-rs), distributed under the
[upstream GPL-3.0 license](../../LICENSE). It is not affiliated with Apple
or YouTube.

The Flutter app uses the existing ytm-rs playback engine. Its internal
package name, platform identifiers, and preference keys intentionally retain
their original names so existing installations can be updated in place.

The [editable icon master](../brand/sonelix.svg) and
[wordmark](../brand/wordmark.svg) live in `mobile/brand`.
Run `python mobile/tool/render_brand.py` from the repository root with
`resvg-py` and Pillow installed to regenerate the native raster assets.
