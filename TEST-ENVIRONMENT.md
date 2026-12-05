# FDFD Test

Independent copy of production commit 18f2a2a253583329912c4c4c7efd522c41f1d8b2.

Online services are deliberately disabled until dedicated test Firebase and roster infrastructure is configured. Never point this build at production or deploy its Worker configuration without isolation. Solo gameplay and local editing remain available.

## Independent multiplayer configuration

Use a new Firebase Spark project with an ID beginning `fdfd-test` (not the production project). Enable email/password authentication and Firestore, deploy the existing room/map rules to that project only, authorize the test hostname, and set the repository Actions variable `TEST_FIREBASE_CONFIG` to the Firebase web app configuration JSON. The client refuses any other project ID. Without this variable, online features remain unavailable. Do not configure a production roster publisher.
