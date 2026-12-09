// Small choices kept in this browser between visits, such as whether the
// sidebar is collapsed. In the browser they live in localStorage; off the web
// (tests) only in memory.
export 'local_prefs_stub.dart'
    if (dart.library.js_interop) 'local_prefs_web.dart';
