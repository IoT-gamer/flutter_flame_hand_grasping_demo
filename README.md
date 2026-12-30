# Flutter Flame Hand Grasping Demo

[![MIT License](https://img.shields.io/github/license/IoT-gamer/flutter_flame_hand_grasping_demo)](https://opensource.org/license/MIT)

<img src="docs/assets/demo.jpg" alt="drawing" height="200"/> <img src="docs/assets/demo2.gif" alt="drawing" height="300"/>

This repository contains a Flutter Flame game demo that showcases real-time hand tracking capabilities to interact with in-game objects. Specifically, it demonstrates how to "grasp" and "crush" a water bottle by detecting the proximity and collision of the user's thumb and index finger tips.

## 🚀 Features

* **Real-time Hand Tracking:** Utilizes the official `mediapipe_vision` plugin (`HandLandmarker` task in `RunningMode.liveStream`) to detect and visualize hand landmarks from the device's camera feed.
* **Deferred Pixel Conversion & GPU Fallback:** Uses `VisionImage.deferred` on Android to skip YUV420-to-RGBA conversion for dropped frames, with automatic GPU-to-CPU delegate fallback.
* **Flame Game Integration:** Integrates hand tracking data into a Flame game environment, allowing for interactive gameplay.
* **Object Grasping:** Detects when the thumb tip and index finger tip are both "colliding" with a virtual water bottle, enabling a "grasping" mechanic.
* **Object Crushing:** When the thumb and index finger tips are touching each other while grasping the bottle, the bottle's sprite changes to a "crushed" state.
* **Responsive Hand Visualization:** Displays the detected hand skeleton and landmarks, dynamically updating their positions with rotation and front-camera mirroring alignment.
* **State Management:** Uses `flutter_bloc` and `flame_bloc` for state management of the hand tracking pipeline.

## 🛠️ Getting Started

These instructions will get you a copy of the project up and running on your local machine for development and testing purposes.

### Prerequisites

* Flutter (Dart SDK `3.14.3+`)
* Android Studio or VS Code with Flutter and Dart plugins
* A physical Android or iOS device with a camera (recommended for real-time performance and GPU delegate testing)

### Installation

1. **Clone the repository:**
    ```bash
    git clone https://github.com/IoT-gamer/flutter_flame_hand_grasping_demo.git
    cd flutter_flame_hand_grasping_demo
    ```

2. **Get dependencies:**
    ```bash
    flutter pub get
    ```

3. **Bundle the MediaPipe model asset:**
    Download and bundle the `hand_landmarker` model into `assets/mediapipe/` before building:
    ```bash
    dart run mediapipe_core:bundle_models
    ```

4. **Configure Camera Permissions (iOS):**
    If building for iOS, ensure `NSCameraUsageDescription` is present in `ios/Runner/Info.plist`:
    ```xml
    <key>NSCameraUsageDescription</key>
    <string>Camera access is required for real-time hand landmark detection.</string>
    ```

5. **Run the application:**
    Connect your physical device and run the app:
    ```bash
    flutter run
    ```
    Ensure you grant camera permissions when prompted on your device.

## ⚙️ How it Works

The application uses the `mediapipe_vision` plugin, which leverages MediaPipe's `HandLandmarker` task in asynchronous `RunningMode.liveStream` mode to detect 21 hand keypoints.

1. **`HandTrackingService`:** Handles camera initialization (locking capture orientation to `DeviceOrientation.landscapeLeft` to match the game's landscape lock), initializes `HandLandmarker` with GPU-to-CPU fallback, wraps camera frames using `VisionImage.deferred` (YUV420-to-RGBA on Android, BGRA8888 on iOS), and streams `HandTrackingFrame` results with per-frame rotation and mirroring metadata.
2. **`HandTrackingCubit`:** Manages the state of the hand tracking pipeline, emitting `HandTrackingInitial`, `HandTrackingLoading`, `HandTrackingSuccess` (with `List<List<NormalizedLandmark>>`, `rotationDegrees`, and `mirrorHorizontally`), and `HandTrackingFailure`.
3. **`HandGraspingGame` (Flame Game):**
    * Initializes the Flame game engine and `HandGraspingWorld`.
    * **`HandVisualizer`:** Starts tracking in `onMount()` after `FlameBlocListenable` attaches to `HandTrackingCubit`. On each `HandTrackingSuccess`, it rotates and mirrors the normalized landmarks into Flame's centered world coordinates and smoothly updates `HandLandmarkComponent` and `HandConnectionComponent`.
    * **`WaterBottle`:** A `SpriteComponent` that represents the interactive object with a `RectangleHitbox` to detect collisions with specific hand landmarks.
    * **Collision Detection:** The `INDEX_FINGER_TIP` and `THUMB_TIP` `HandLandmarkComponent`s have `CircleHitbox`es. When these hitboxes collide with the `WaterBottle`'s hitbox, the game logic determines if the bottle is being "grasped" or "crushed."
    * **Grasping Logic:** The `WaterBottle` tracks which fingertips are currently colliding with it. If both the index and thumb tips are colliding, the bottle interpolates toward the midpoint between those two landmarks.
    * **Crushing Logic:** A separate collision check between the `INDEX_FINGER_TIP` and `THUMB_TIP` components determines if the fingers are touching. If they are touching while grasping the bottle, the `WaterBottle` switches to its crushed sprite.

## 📂 Project Structure

```bash
lib/
  cubit/
    hand_tracking_cubit.dart    # BLoC for managing hand tracking state
    hand_tracking_state.dart    # States for HandTrackingCubit
  game/
    components/
      hand_connection_component.dart  # Visualizes connections between landmarks
      hand_landmark_component.dart    # Visualizes individual landmarks
      hand_visualizer.dart            # Orchestrates hand visualization
      line_component.dart             # Utility for drawing lines in Flame
      status.dart                     # Displays status messages in-game
      water_bottle.dart               # The interactive water bottle object
    game.dart                   # Main Flutter widget for the Flame game
    hand_grasping_game.dart     # The core FlameGame class
  models/
    hand_connections.dart       # Defines hand landmark connections
    hand_landmark.dart          # Enum for hand landmark types
  services/
    hand_tracking_service.dart  # Handles camera and MediaPipe HandLandmarker stream
  main.dart                     # Entry point of the Flutter application
pubspec.yaml                    # Project dependencies, assets, and MediaPipe model hooks
```

## Assets
The game uses the following assets declared in `pubspec.yaml`:
* `assets/images/water_bottle.png`
* `assets/images/water_bottle_crushed.png`
* `assets/mediapipe/` (generated via `dart run mediapipe_core:bundle_models`)

## 📱 Platform Support
| Platform | Supported | Tested |
| :------- | :-------: | :----: |
| **Android**| ✅        | ✅     |
| **iOS** | ✅        | ❌     |

## ❗ Troubleshooting
* Stuck on `"Initializing hand tracking..."` or missing model error: Make sure you ran `dart run mediapipe_core:bundle_models` after `flutter pub get` and performed a full restart (not hot reload).
* **Camera permissions:** Ensure camera access is granted on the device.
* **No hand detected:** Try adjusting the lighting, moving your hand slightly further from the camera, or moving more slowly.
* **Grasping doesn't move the bottle:** Make sure both the thumb tip and index fingertip stay inside the water bottle's hitbox and try slower motion.

## 🚧 Future Work / Known Issues
* **iOS Verification:** iOS is now supported via `mediapipe_vision`, though physical-device testing and orientation verification on iOS are still pending.
* **Multi-hand Support:** The current implementation tracks a single hand (`numHands: 1`). Extending it to multiple hands involves increasing `numHands` and managing per-hand landmark components and interactions.

## 📄 License
This project is licensed under the MIT License - see the `LICENSE` file for details.