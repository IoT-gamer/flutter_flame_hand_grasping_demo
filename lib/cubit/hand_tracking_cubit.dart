import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:camera/camera.dart';
import 'package:equatable/equatable.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

import '../services/hand_tracking_service.dart';

part 'hand_tracking_state.dart';

class HandTrackingCubit extends Cubit<HandTrackingState> {
  final HandTrackingService _handTrackingService = HandTrackingService();

  HandTrackingCubit() : super(HandTrackingInitial());

  Future<void> startTracking() async {
    try {
      emit(HandTrackingLoading());

      await _handTrackingService.initialize();
      final controller = _handTrackingService.cameraController;

      if (controller == null) {
        emit(const HandTrackingFailure('Camera controller is not available.'));
        return;
      }

      emit(HandTrackingSuccess(controller: controller));

      await _handTrackingService.startImageStream(
        (frame) {
          if (isClosed) return;
          if (state is HandTrackingSuccess) {
            final currentState = state as HandTrackingSuccess;
            emit(
              currentState.copyWith(
                hands: frame.hands,
                rotationDegrees: frame.rotationDegrees,
                mirrorHorizontally: frame.mirrorHorizontally,
              ),
            );
          }
        },
        onError: (err) {
          if (!isClosed) {
            emit(HandTrackingFailure('Inference error: $err'));
          }
        },
      );
    } catch (e, st) {
      debugPrint('HandTrackingCubit failed: $e\n$st');
      if (!isClosed) {
        emit(HandTrackingFailure(e.toString()));
      }
    }
  }

  Future<void> stopTracking() => _handTrackingService.stopImageStream();

  @override
  Future<void> close() async {
    await _handTrackingService.dispose();
    return super.close();
  }
}
