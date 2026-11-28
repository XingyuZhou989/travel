# Local preview fix for `jekyll serve`. GitHub Pages ignores _plugins, so this never touches the live site.
#
# WEBrick answers a request carrying a matching `If-Range` header with "304 Not Modified" and no body.
# Browsers send If-Range when they resume downloading a video, so playback dies at once with
# "PIPELINE_ERROR_READ: data source error". The HTTP spec says a matching If-Range means
# "send the requested range" (206), and a stale one means "send the whole file" (200).

require "webrick"

module TravelSite
  module IfRangeFix
    def not_modified?(req, res, mtime, etag)
      header = req.instance_variable_get(:@header)
      if_range = header.delete("if-range")
      header.delete("range") if if_range && !if_range_current?(if_range.join(", "), res, mtime)
      super
    ensure
      header["if-range"] = if_range if header && if_range
    end

    private

    def if_range_current?(value, res, mtime)
      Time.httpdate(value) >= mtime
    rescue ArgumentError
      WEBrick::HTTPUtils.split_header_value(value).include?(res["etag"])
    end
  end
end

handler = WEBrick::HTTPServlet::DefaultFileHandler
handler.prepend(TravelSite::IfRangeFix) unless handler < TravelSite::IfRangeFix
