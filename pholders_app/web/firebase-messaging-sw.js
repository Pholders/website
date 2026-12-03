/*
  Push notifications while PHolders is closed or in a background tab.

  Firebase Cloud Messaging wakes this service worker when the backend sends a
  push, and it shows the notification itself. While a PHolders tab is in
  front, the page gets the message instead (see web_push_service.dart).

  The Firebase version must match the JS SDK firebase_core loads
  (supportedFirebaseJsSdkVersion in firebase_core_web). Update both together.
*/

// Clicking a notification opens the page it is about: focus a PHolders tab
// if one is open, or open one. Registered before Firebase loads, so it runs
// instead of Firebase's own click handler.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.stopImmediatePropagation();

  const data = (event.notification.data && event.notification.data.FCM_MSG &&
    event.notification.data.FCM_MSG.data) || {};
  // Only paths on this site: a push cannot send the user anywhere else.
  const path = typeof data.link === 'string' && data.link.startsWith('/') &&
    !data.link.startsWith('//') ? data.link : '/doctor/notifications';
  const url = new URL(path, self.location.origin).href;

  event.waitUntil((async () => {
    const tabs = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const tab of tabs) {
      if (new URL(tab.url).origin === self.location.origin) {
        await tab.focus();
        if ('navigate' in tab) return tab.navigate(url);
        return;
      }
    }
    return clients.openWindow(url);
  })());
});

importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');

// The same project as lib/firebase_options.dart.
firebase.initializeApp({
  apiKey: 'AIzaSyDQoaY0DithSKYFFq7sP77KR1Tu2uSmjRU',
  authDomain: 'pholders-55212.firebaseapp.com',
  projectId: 'pholders-55212',
  storageBucket: 'pholders-55212.firebasestorage.app',
  messagingSenderId: '800932307691',
  appId: '1:800932307691:web:ae69057f6f9fc4db9554ae',
  measurementId: 'G-DVZ78GLKWJ',
});

// Pushes from the backend carry a title and body, which Firebase shows
// without help; this only sets up the messaging instance that receives them.
firebase.messaging();
