import 'dart:ui';
import 'package:flutter/material.dart';

class Enemy {
  Offset position;
  Offset velocity;
  double radius;
  bool isDestroyed;
  final int points = 500;

  Enemy({
    required this.position,
    this.velocity = const Offset(0, 0),
    this.radius = 25,
    this.isDestroyed = false,
  });

  void update() {
    // Aplicar gravedad
    velocity = Offset(velocity.dx, velocity.dy + 0.5);

    // Aplicar fricción
    velocity = velocity * 0.98;

    // Actualizar posición
    position = position + velocity;

    // Detener si velocidad es muy baja
    if (velocity.distance < 0.5) {
      velocity = const Offset(0, 0);
    }
  }

  void handleGroundCollision(double groundY) {
    if (position.dy + radius >= groundY) {
      position = Offset(position.dx, groundY - radius);
      velocity = Offset(velocity.dx * 0.9, -velocity.dy * 0.4);

      if (velocity.dy.abs() < 0.5) {
        velocity = Offset(velocity.dx, 0);
      }
    }
  }

  void destroy() {
    isDestroyed = true;
  }

  bool collidesWith(Offset point, double otherRadius) {
    double distance = (position - point).distance;
    return distance < (radius + otherRadius);
  }
}
