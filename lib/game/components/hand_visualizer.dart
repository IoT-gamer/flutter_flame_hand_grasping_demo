import 'dart:async';

import 'package:flame/components.dart';
import 'package:flame_bloc/flame_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../cubit/hand_tracking_cubit.dart';
import '../../models/hand_connections.dart';
import '../../models/hand_landmark.dart';
import '../hand_grasping_game.dart';
import 'hand_connection_component.dart';
import 'hand_landmark_component.dart';

/// A component responsible for visualizing hand landmarks and connections.
class HandVisualizer extends Component
    with
        FlameBlocListenable<HandTrackingCubit, HandTrackingState>,
        HasGameReference<HandGraspingGame> {
  final Map<HandLandmark, HandLandmarkComponent> _landmarkComponents = {};
  final List<HandConnectionComponent> _connectionComponents = [];
  static const double _smoothingFactor = 0.3;

  // A property to define which landmarks should have hitboxes
  final Set<HandLandmark> landmarksWithHitboxes;

  HandVisualizer({this.landmarksWithHitboxes = const {}}) : super();

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    children.register<HandLandmarkComponent>();

    // Initialize all landmark components (invisible initially)
    for (final landmarkType in HandLandmark.values) {
      final landmarkComponent = HandLandmarkComponent(
        landmarkType: landmarkType,
        position: Vector2(game.gameWidth * 2, game.gameHeight * 2),
        radius: 8.0,
        paint: Paint()..color = Colors.greenAccent.withAlpha(200),
        hasHitbox: landmarksWithHitboxes.contains(landmarkType),
      );
      _landmarkComponents[landmarkType] = landmarkComponent;
      add(landmarkComponent);
    }

    // Initialize all connection components
    for (final connection in HandConnections.connections) {
      final startLandmarkType = connection[0];
      final endLandmarkType = connection[1];

      final startComponent = _landmarkComponents[startLandmarkType]!;
      final endComponent = _landmarkComponents[endLandmarkType]!;
      final connectionComponent = HandConnectionComponent(
        startLandmark: startComponent,
        endLandmark: endComponent,
        paint: Paint()
          ..color = Colors.blueAccent.withAlpha(180)
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round,
      );
      _connectionComponents.add(connectionComponent);
      add(connectionComponent);
    }

    _toggleVisibility(false);
  }

  @override
  void onMount() {
    super.onMount();
    // Sync current state, then start tracking now that the Bloc listener is active.
    onNewState(bloc.state);
    if (bloc.state is HandTrackingInitial) {
      unawaited(game.handTrackingCubit.startTracking());
    }
  }

  /// Toggles the visibility of all landmark and connection components.
  void _toggleVisibility(bool visible) {
    for (final component in _landmarkComponents.values) {
      component.isVisible = visible;
    }
    for (final component in _connectionComponents) {
      component.isVisible = visible;
    }
  }

  @override
  void onNewState(HandTrackingState state) {
    if (state is HandTrackingSuccess) {
      if (state.hands.isNotEmpty) {
        game.handGraspingWorld.status.text = '';
        _toggleVisibility(true);

        final landmarks = state.hands.first;

        for (final landmarkType in HandLandmark.values) {
          final lm = landmarks[landmarkType.value];

          // Rotate normalized coordinates into upright screen space, then mirror for front camera.
          final (rx, ry) = switch (state.rotationDegrees % 360) {
            90 => (1.0 - lm.y, lm.x),
            180 => (1.0 - lm.x, 1.0 - lm.y),
            270 => (lm.y, 1.0 - lm.x),
            _ => (lm.x, lm.y),
          };
          final nx = state.mirrorHorizontally ? (1.0 - rx) : rx;

          // Map normalized [0, 1] coordinates to Flame's centered world space.
          final scaledX = nx * game.gameWidth - game.gameWidth / 2;
          final scaledY = ry * game.gameHeight - game.gameHeight / 2;
          final targetPosition = Vector2(scaledX, scaledY);

          final component = _landmarkComponents[landmarkType]!;
          if (component.position == Vector2.zero()) {
            component.position = targetPosition;
          } else {
            component.position.lerp(targetPosition, _smoothingFactor);
          }
        }
      } else {
        game.handGraspingWorld.status.text = 'no hand detected';
        _toggleVisibility(false);
      }
    } else if (state is HandTrackingLoading) {
      game.handGraspingWorld.status.text = 'Initializing hand tracking...';
      _toggleVisibility(false);
    } else if (state is HandTrackingFailure) {
      game.handGraspingWorld.status.text = 'Error: ${state.error}';
      _toggleVisibility(false);
    } else if (state is HandTrackingInitial) {
      game.handGraspingWorld.status.text = 'Waiting to start hand tracking...';
      _toggleVisibility(false);
    }
  }
}
