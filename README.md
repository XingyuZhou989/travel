# Travel videos

Short travel clips, published at [xingyuzhou.org/travel](https://xingyuzhou.org/travel). Built on the same Plain Jekyll theme as the blog.

## Adding a video

1. Put the original export in this folder (`*.mov` files are git-ignored and never published).
2. Make the web copy. This crops the black bars, scales to 1920×1080 and writes `videos/<name>.mp4` plus a poster `videos/<name>.jpg`:

   ```bash
   scripts/encode.sh my_clip.mov my-clip
   ```

3. Add an entry to `_data/videos.yml` (title, place, date with time and UTC offset, file, poster, optional `focus`).

The newest three videos start expanded; change `open_count` in `_config.yml`. The cinema crop and bar thickness are `--picture` and `--frame` in `_sass/travel.scss`.

## Local preview

```bash
bundle exec jekyll serve --port 4001
```

then open http://localhost:4001/travel/. `_plugins/webrick_if_range.rb` fixes video playback in this local server only; GitHub Pages ignores it.
