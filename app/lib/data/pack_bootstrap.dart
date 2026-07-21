/// Decides whether the bundled puzzle pack should be copied over the installed
/// copy. Copies on first install (no pack file yet) or whenever the bundled
/// pack is a newer version than the one last installed. Never considers the
/// progress database — that is always separate and untouched.
bool shouldCopyPack({
  required int bundledVersion,
  required int installedVersion,
  required bool packExists,
}) =>
    !packExists || bundledVersion > installedVersion;
