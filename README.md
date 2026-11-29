# Travel videos

Short travel clips, published at [xingyuzhou.org/travel](https://xingyuzhou.org/travel). Built on the same Plain Jekyll theme as the blog.

## Adding a video

1. Put the original export in this folder (`*.mov` files are git-ignored and never published).
2. Make the web copy. This crops the black bars, scales to 1920×1080 and writes `videos/<name>.mp4` plus a poster `videos/<name>.jpg`:

   ```bash
   scripts/encode.sh my_clip.mov my-clip
   ```

3. Add an entry to `_data/videos.yml` (title, place, date with time and UTC offset, file, poster, optional `focus`).

End cards: if a clip ends with black and then a small block of text (like "To be continued"), the script finds it and crops the black ending separately, so the card sits at exactly the middle of the page on every clip. It uses the clip's `focus` from `_data/videos.yml`, so for a new clip add the entry first (or run the script again after setting `focus`), and re-run it whenever you change that clip's `focus`.

The newest three videos start expanded; change `open_count` in `_config.yml`. The cinema crop and bar thickness are `--picture` and `--frame` in `_sass/travel.scss`.

## Local preview

```bash
bundle exec jekyll serve --port 4001
```

then open http://localhost:4001/travel/. `_plugins/webrick_if_range.rb` fixes video playback in this local server only; GitHub Pages ignores it.
