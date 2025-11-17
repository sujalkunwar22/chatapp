import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
              'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCp1vWujIgHkzpOa5LhzPw8Dqyrp6y585c',
    appId: '1:266319212572:android:84740e8d422460d05c2fd9',
    messagingSenderId: '266319212572',
    projectId: 'sushant-25f99',
    storageBucket: 'sushant-25f99.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAQMhmiXup0wgetyxFgqPTpDDyQQ9VYJQ8',
    appId: '1:266319212572:ios:e359c007245194335c2fd9',
    messagingSenderId: '266319212572',
    projectId: 'sushant-25f99',
    storageBucket: 'sushant-25f99.firebasestorage.app',
    iosClientId: '266319212572-ogilkejj5acge57dq9b45nabbrgelo5t.apps.googleusercontent.com',
    iosBundleId: 'com.example.demochatapp.demochatapp.chatappsujal.sushantchatapp',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBRP_t0RJChYOu6DZMtmf2RuKxfNZIgi9k',
    appId: '1:266319212572:web:66d153c695d3dda25c2fd9',
    messagingSenderId: '266319212572',
    projectId: 'sushant-25f99',
    authDomain: 'sushant-25f99.firebaseapp.com',
    storageBucket: 'sushant-25f99.firebasestorage.app',
    measurementId: 'G-VJ2CWDT6BK',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyAQMhmiXup0wgetyxFgqPTpDDyQQ9VYJQ8',
    appId: '1:266319212572:ios:e359c007245194335c2fd9',
    messagingSenderId: '266319212572',
    projectId: 'sushant-25f99',
    storageBucket: 'sushant-25f99.firebasestorage.app',
    iosClientId: '266319212572-ogilkejj5acge57dq9b45nabbrgelo5t.apps.googleusercontent.com',
    iosBundleId: 'com.example.demochatapp.demochatapp.chatappsujal.sushantchatapp',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyBRP_t0RJChYOu6DZMtmf2RuKxfNZIgi9k',
    appId: '1:266319212572:web:23b163ae53f817a85c2fd9',
    messagingSenderId: '266319212572',
    projectId: 'sushant-25f99',
    authDomain: 'sushant-25f99.firebaseapp.com',
    storageBucket: 'sushant-25f99.firebasestorage.app',
    measurementId: 'G-Q4PQ8ZKVTZ',
  );

}