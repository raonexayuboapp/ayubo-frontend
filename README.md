# ayubo_customer_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Notification delivery

Product saves with a newly active or materially changed discount and order
status transitions publish inbox entries with the successful database
transaction. The notification centre reads those entries even when push is
unavailable. Inbox entries are opened as full messages.

On PHP-FPM, a successful admin response starts a bounded push attempt after
the response has been sent. Keep the existing backend maintenance command
scheduled to deliver remaining notifications, retry transient push failures,
publish manual campaigns, and pick up scheduled offers when they activate.

    php src/bin/maintenance.php

For Android push, add the deployment project's configuration at
`android/app/google-services.json`. The Gradle plugin applies it when the file
is present. Register Android application ID `com.example.ayubo_customer_app` or
the application ID used by the deployment. The FlutterFire dependencies
require Flutter 3.44 or later and Android API 24 or later.

Set `GOOGLE_APPLICATION_CREDENTIALS` on the backend worker to the absolute path
of a service-account JSON file for the same Firebase project. Enable the FCM
HTTP v1 API under Project settings > Cloud Messaging. For a dedicated service account, grant Firebase Cloud Messaging API Admin in Google Cloud IAM. Set
`FCM_PROMOTIONAL_PURPOSE` to the existing purpose used by consent records and
push preferences if promotional push delivery is enabled for the deployment.

The repository currently has no iOS runner. An iOS build needs a runner
registered in Firebase, the Firebase application configuration, APNs
credentials, Push Notifications and Remote notifications capabilities, and
the Firebase Installation ID setting in `Info.plist`. The Dart integration
also accepts the build defines `FIREBASE_API_KEY`, `FIREBASE_APP_ID`,
`FIREBASE_SENDER_ID`, and `FIREBASE_PROJECT_ID` for platform Firebase options.
