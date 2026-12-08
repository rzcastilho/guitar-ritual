// Fake of the YouTube IFrame API for the e2e suite (research R-15). Installed by
// `installFakePlayer()` as the body of the intercepted `https://www.youtube.com/iframe_api`.
// Video ids drive the behavior: removed0001 → error 100, noembed0001 → 101, broken00001 → 5,
// short000001 → 210 s long, noslow00001 → no speed choices; any other id lasts 1200 s.
// Position advances with `Date.now()` (so `page.clock` drives it) times the playback rate.
(function () {
  var STATE = { ENDED: 0, PLAYING: 1, PAUSED: 2, BUFFERING: 3, CUED: 5 };
  var DURATIONS = { short000001: 210 };
  var ERRORS = { removed0001: 100, noembed0001: 101, broken00001: 5 };

  function FakePlayer(host, options) {
    var self = this;
    var events = options.events || {};
    var videoId = null;
    var base = 0;
    var since = null;
    var end = Infinity;
    var rate = 1;
    var iframe = document.createElement("iframe");
    iframe.setAttribute("data-fake-youtube", "true");
    iframe.title = "fake video";
    var parent = typeof host === "string" ? document.getElementById(host) : host;
    parent.appendChild(iframe);
    window.__fakePlayers = (window.__fakePlayers || []).concat([self]);
    self.calls = [];

    function now() {
      if (since === null) return base;
      return base + ((Date.now() - since) / 1000) * rate;
    }
    function state(code) {
      if (events.onStateChange) events.onStateChange({ data: code });
    }
    function checkEnd() {
      if (since !== null && now() >= end) {
        base = end;
        since = null;
        state(STATE.ENDED);
      }
    }
    setInterval(checkEnd, 100);

    function load(opts, autoplay) {
      videoId = opts.videoId;
      base = opts.startSeconds || 0;
      end = opts.endSeconds || Infinity;
      since = null;
      self.calls.push(autoplay ? "loadVideoById" : "cueVideoById");
      setTimeout(function () {
        if (ERRORS[videoId]) return events.onError && events.onError({ data: ERRORS[videoId] });
        if (autoplay) {
          since = Date.now();
          state(STATE.PLAYING);
        } else {
          state(STATE.CUED);
        }
      }, 50);
    }

    self.loadVideoById = function (opts) { load(opts, true); };
    self.cueVideoById = function (opts) { load(opts, false); };
    self.playVideo = function () { self.calls.push("play"); base = now(); since = Date.now(); state(STATE.PLAYING); };
    self.pauseVideo = function () { self.calls.push("pause"); base = now(); since = null; state(STATE.PAUSED); };
    self.seekTo = function (seconds) { self.calls.push("seek:" + seconds); base = seconds; if (since !== null) since = Date.now(); };
    self.getCurrentTime = function () { return now(); };
    self.getDuration = function () { return DURATIONS[videoId] || 1200; };
    self.getAvailablePlaybackRates = function () { return videoId === "noslow00001" ? [1] : [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]; };
    self.setPlaybackRate = function (r) { base = now(); if (since !== null) since = Date.now(); rate = r; };
    self.getPlayerState = function () { return since === null ? STATE.PAUSED : STATE.PLAYING; };
    self.destroy = function () { self.calls.push("destroy"); iframe.remove(); };

    setTimeout(function () { if (events.onReady) events.onReady({ target: self }); }, 10);
  }

  window.YT = { Player: FakePlayer, PlayerState: STATE };
  if (typeof window.onYouTubeIframeAPIReady === "function") window.onYouTubeIframeAPIReady();
})();
