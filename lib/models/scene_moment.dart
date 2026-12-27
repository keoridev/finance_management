import 'dart:math' as math;

/// The light over the land behind the capybara.
enum DayLight { dawn, day, dusk, night }

/// What the sky looks like at some time: which light it is, how far the sun or
/// the moon has gone from the left edge to the right one, whether it snows.
class SceneMoment {
  final DayLight light;

  /// From 0 at sunrise to 1 at sunset; at night the same for the moon.
  final double way;
  final bool isWinter;

  const SceneMoment({required this.light, required this.way, this.isWinter = false});

  /// A land without the time: a day that does not end.
  static const SceneMoment still = SceneMoment(light: DayLight.day, way: 0.14);
  static const SceneMoment stillNight = SceneMoment(light: DayLight.night, way: 0.14);

  /// Bishkek; in the other towns the sun rises within half an hour of it.
  static const double _latitude = 42.87, _longitude = 74.59, _zone = 6;

  /// The hours of the clock when the sun comes up and goes down.
  static ({double rise, double set}) sunHours(DateTime day) {
    final number = DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(day.year)).inDays + 1;
    const rad = math.pi / 180;
    final tilt = -23.44 * rad * math.cos(2 * math.pi * (number + 10) / 365);
    // The sun is up to a quarter of an hour ahead of the clock or behind it.
    final b = 2 * math.pi * (number - 81) / 364;
    final ahead = (9.87 * math.sin(2 * b) - 7.53 * math.cos(b) - 1.5 * math.sin(b)) / 60;
    final noon = 12 + _zone - _longitude / 15 - ahead;
    final half = math.acos(
      (math.sin(-0.83 * rad) - math.sin(_latitude * rad) * math.sin(tilt)) /
          (math.cos(_latitude * rad) * math.cos(tilt)),
    ) / rad / 15;
    return (rise: noon - half, set: noon + half);
  }

  factory SceneMoment.at(DateTime now) {
    final (:rise, :set) = sunHours(now);
    final hour = now.hour + now.minute / 60;
    final light = switch (hour) {
      _ when hour < rise - 0.6 || hour >= set + 0.6 => DayLight.night,
      _ when hour < rise + 1 => DayLight.dawn,
      _ when hour >= set - 1 => DayLight.dusk,
      _ => DayLight.day,
    };
    final night = 24 - set + rise;
    final way = light == DayLight.night
        ? (hour >= set ? hour - set : hour + 24 - set) / night
        : (hour - rise) / (set - rise);
    return SceneMoment(
      light: light,
      way: way.clamp(0.0, 1.0),
      isWinter: now.month == 12 || now.month <= 2,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SceneMoment && other.light == light && other.way == way && other.isWinter == isWinter;

  @override
  int get hashCode => Object.hash(light, way, isWinter);
}
