part of 'hand_tracking_cubit.dart';

abstract class HandTrackingState extends Equatable {
  const HandTrackingState();

  @override
  List<Object?> get props => [];
}

class HandTrackingInitial extends HandTrackingState {}

class HandTrackingLoading extends HandTrackingState {}

class HandTrackingSuccess extends HandTrackingState {
  final CameraController controller;
  final List<List<NormalizedLandmark>> hands;
  final int rotationDegrees;
  final bool mirrorHorizontally;

  const HandTrackingSuccess({
    required this.controller,
    this.hands = const [],
    this.rotationDegrees = 0,
    this.mirrorHorizontally = true,
  });

  @override
  List<Object?> get props => [
    controller,
    hands,
    rotationDegrees,
    mirrorHorizontally,
  ];

  HandTrackingSuccess copyWith({
    List<List<NormalizedLandmark>>? hands,
    int? rotationDegrees,
    bool? mirrorHorizontally,
  }) {
    return HandTrackingSuccess(
      controller: controller,
      hands: hands ?? this.hands,
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      mirrorHorizontally: mirrorHorizontally ?? this.mirrorHorizontally,
    );
  }
}

class HandTrackingFailure extends HandTrackingState {
  final String error;

  const HandTrackingFailure(this.error);

  @override
  List<Object?> get props => [error];
}
