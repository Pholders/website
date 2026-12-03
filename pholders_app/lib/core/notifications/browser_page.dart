// What the push service needs from the browser page itself: whether it is
// in front, showing a system notification from it, and remembering that
// the user switched browser notifications off. Off the web (tests), a stub
// that does nothing.
export 'browser_page_stub.dart'
    if (dart.library.js_interop) 'browser_page_web.dart';
