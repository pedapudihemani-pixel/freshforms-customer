import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for `fresh-farms-9a077` generated from
/// `android/app/google-services.json`.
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
      default:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyD9rsAOLs5CNZbDnCaOtyoCaruQoG3znJ0',
    appId: '1:556737235453:android:14940c89ed7ef6e5747194',
    messagingSenderId: '556737235453',
    projectId: 'fresh-farms-9a077',
    authDomain: 'fresh-farms-9a077.firebaseapp.com',
    storageBucket: 'fresh-farms-9a077.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD9rsAOLs5CNZbDnCaOtyoCaruQoG3znJ0',
    appId: '1:556737235453:android:14940c89ed7ef6e5747194',
    messagingSenderId: '556737235453',
    projectId: 'fresh-farms-9a077',
    storageBucket: 'fresh-farms-9a077.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD9rsAOLs5CNZbDnCaOtyoCaruQoG3znJ0',
    appId: '1:556737235453:android:14940c89ed7ef6e5747194',
    messagingSenderId: '556737235453',
    projectId: 'fresh-farms-9a077',
    storageBucket: 'fresh-farms-9a077.firebasestorage.app',
    iosBundleId: 'com.freshfarms.customer',
  );
}
