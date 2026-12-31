# Spawne

Spawne is a SwiftUI social gaming app for iPhone. Players can discover games, add friends, join party and Majlis lobbies, share posts, and chat. The app also includes Daily Drop quizzes, rewards, and tournaments with separate Player, Game Host, and Admin workflows.

IT8108 · Section 05, Group 02 · Bahrain Polytechnic

## Run in Xcode

1. Clone this repository and open `Spawne.xcodeproj`.
2. Use Xcode with an iOS 27.2 or newer simulator runtime and support for the project's Xcode format. Allow Xcode to resolve the Firebase packages through Swift Package Manager.
3. Select the **Spawne** scheme and an iPhone simulator. The group used **iPhone 18 Pro (iOS 27.2)**.
4. Press **⌘R**. Keep the simulator online for Firebase, media uploads, and the game catalog.
5. Sign in with a grading account supplied in the private submission README, create an account, or use guest access. Firebase Authentication custom claims control the Game Host and Admin tools.

## Backend configuration

The submitted build uses the shared Firebase project `spawne-e3232` through the included `Spawne/GoogleService-Info.plist`. It is ready to connect to the shared backend. The Daily Drop question sets are already imported there. Firebase security-rule fragments and feature setup notes are in [firebase/](firebase/).

For a separate deployment, register the iOS app with your own Firebase project, replace the plist, enable Email/Password and Anonymous authentication, and configure Firestore with rules that match the app’s features. Configure your own Cloudinary upload settings and RAWG access for that deployment.

## Libraries and external services

| Dependency | Use |
| --- | --- |
| [Firebase iOS SDK](https://github.com/firebase/firebase-ios-sdk) | FirebaseCore, FirebaseAuth, and FirebaseFirestore |
| [Cloudinary](https://cloudinary.com/documentation) | Profile, tournament, chat, and feed media |
| [RAWG Video Games Database API](https://rawg.io/apidocs) | Game catalog, metadata, and cover art |
| [Open Trivia Database](https://opentdb.com/) | Daily Drop question bank |
| [Unsplash](https://unsplash.com/) | Play hub photograph |
| Apple frameworks | SwiftUI, PhotosUI, AVFoundation, AVKit, and UserNotifications |

## Team

| Name | Student ID |
| --- | --- |
| Lujayn Saleh | 202402710 |
| Aesha Janahi | 202402844 |
| Yara Ayman | 202408064 |
| Marwa Munawar Alhoda | 202401555 |
| Noor Ebrahim Y. Al Tooq | 202402786 |
| Naba Nasser | 202203939 |
