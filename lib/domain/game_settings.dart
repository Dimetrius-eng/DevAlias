import 'difficulty.dart';
import 'team.dart';
import 'word_category.dart';

class GameSettings {
  GameSettings({
    Team? firstTeam,
    Team? secondTeam,
    List<Team>? teams,
    required this.roundDuration,
    this.roundCount = 3,
    this.targetScore = 10,
    required this.difficulty,
    required Set<WordCategory> categories,
  }) : assert(
         teams != null || (firstTeam != null && secondTeam != null),
         'Provide teams or the legacy first/second teams.',
       ),
       teams = List.unmodifiable(teams ?? [firstTeam!, secondTeam!]),
       categories = Set.unmodifiable(categories);

  final List<Team> teams;
  final Duration roundDuration;
  final int roundCount;
  final int targetScore;
  final Difficulty difficulty;
  final Set<WordCategory> categories;

  /// Compatibility accessors for games saved before multi-team support.
  Team get firstTeam => teams.first;
  Team get secondTeam => teams[1];

  bool get canStart {
    return teams.length >= 2 &&
        teams.every((team) => team.hasName) &&
        teams.map((team) => team.name).toSet().length == teams.length &&
        roundDuration > Duration.zero &&
        targetScore >= 1 &&
        targetScore <= 200 &&
        categories.isNotEmpty;
  }
}
