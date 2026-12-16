import '../models/app_version.dart';

/// True if [remote] is a newer release than the installed app.
///
/// [remote] is `1.2.3` or `1.2.3+4`. The build number is only compared when
/// [remote] includes one. A version that can't be parsed is never newer, so a
/// typo in the admin panel can't lock users out.
bool isNewerVersion(
  String remote, {
  required String localVersion,
  required String localBuild,
}) {
  final remoteParts = remote.trim().split('+');
  if (remoteParts.length > 2) return false;

  final remoteNumbers = _parseVersion(remoteParts[0]);
  final localNumbers = _parseVersion(localVersion);
  if (remoteNumbers == null || localNumbers == null) return false;

  final length = remoteNumbers.length > localNumbers.length
      ? remoteNumbers.length
      : localNumbers.length;
  for (var i = 0; i < length; i++) {
    final r = i < remoteNumbers.length ? remoteNumbers[i] : 0;
    final l = i < localNumbers.length ? localNumbers[i] : 0;
    if (r != l) return r > l;
  }

  if (remoteParts.length < 2) return false;
  final remoteBuild = int.tryParse(remoteParts[1]);
  final installedBuild = int.tryParse(localBuild);
  if (remoteBuild == null || installedBuild == null) return false;
  return remoteBuild > installedBuild;
}

List<int>? _parseVersion(String value) {
  final numbers = <int>[];
  for (final part in value.trim().split('.')) {
    final number = int.tryParse(part);
    if (number == null || number < 0) return null;
    numbers.add(number);
  }
  return numbers;
}

/// Whether the update screen should be shown for [latest].
bool shouldPromptForUpdate(
  AppVersion latest, {
  required String localVersion,
  required String localBuild,
  String? skippedVersion,
}) {
  // Without a download link the screen would be a dead end.
  if ((latest.apkUrl ?? '').trim().isEmpty) return false;
  if (!isNewerVersion(
    latest.versionCode,
    localVersion: localVersion,
    localBuild: localBuild,
  )) {
    return false;
  }
  return latest.isMandatory || latest.versionCode != skippedVersion;
}
