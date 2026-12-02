.pragma library

function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v));
}

function pad2(n) {
    n = Math.floor(Math.abs(n));
    return (n < 10 ? "0" : "") + n;
}

// mm:ss, or h:mm:ss when the value reaches an hour.
function fmt(seconds) {
    if (!isFinite(seconds) || seconds <= 0)
        return "00:00";
    var s = Math.floor(seconds % 60);
    var m = Math.floor(seconds / 60) % 60;
    var h = Math.floor(seconds / 3600);
    return h > 0 ? h + ":" + pad2(m) + ":" + pad2(s) : pad2(m) + ":" + pad2(s);
}

// PotPlayer-style fixed-width clock: hh:mm:ss.
function fmtLong(seconds) {
    if (!isFinite(seconds) || seconds < 0)
        seconds = 0;
    var s = Math.floor(seconds % 60);
    var m = Math.floor(seconds / 60) % 60;
    var h = Math.floor(seconds / 3600);
    return pad2(h) + ":" + pad2(m) + ":" + pad2(s);
}

function fileTitle(url) {
    var s = String(url);
    var slash = Math.max(s.lastIndexOf("/"), s.lastIndexOf("\\"));
    if (slash >= 0)
        s = s.substring(slash + 1);
    return decodeURIComponent(s);
}

// Directory URL of a file URL (including the trailing separator).
function directoryOf(url) {
    var s = String(url);
    var slash = Math.max(s.lastIndexOf("/"), s.lastIndexOf("\\"));
    return s.substring(0, slash + 1);
}

// Convert a file:// URL to a local path for native tools such as mpv.
function urlToPath(url) {
    var s = String(url);
    if (s.indexOf("file://") === 0)
        s = s.substring(7);
    return decodeURIComponent(s);
}

// Subtitle extensions libmpv can load through sub-add.
var SUBTITLE_FILTERS = [
    "srt", "ass", "ssa", "sub", "idx", "vtt", "sup", "smi", "sami", "mpl", "txt"
];

function isSubtitleUrl(url) {
    var s = String(url);
    var cut = Math.max(s.lastIndexOf("?"), s.lastIndexOf("#"));
    if (cut >= 0)
        s = s.substring(0, cut);
    var dot = s.lastIndexOf(".");
    var slash = Math.max(s.lastIndexOf("/"), s.lastIndexOf("\\"));
    if (dot <= slash)
        return false;
    return SUBTITLE_FILTERS.indexOf(s.substring(dot + 1).toLowerCase()) >= 0;
}

// Extensions used to list a playing file's siblings without opening them.
var MEDIA_FILTERS = [
    "*.mp4", "*.mkv", "*.webm", "*.avi", "*.mov", "*.m4v", "*.wmv", "*.flv",
    "*.ts", "*.m2ts", "*.mpg", "*.mpeg", "*.3gp", "*.mp3", "*.flac", "*.wav",
    "*.m4a", "*.ogg", "*.opus", "*.aac", "*.wma", "*.aiff"
];
