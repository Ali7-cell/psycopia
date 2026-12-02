enum UserRole {
  athlete,
  therapist,
  researcher,
}

extension UserRoleExtension on UserRole {
  String get displayName {
    switch (this) {
      case UserRole.athlete:
        return 'Athlete';
      case UserRole.therapist:
        return 'Therapist';
      case UserRole.researcher:
        return 'Researcher';
    }
  }
}
