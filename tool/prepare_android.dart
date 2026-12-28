import 'dart:io';

const requiredMinSdk = 24;

Future<void> main() async {
  final manifest = File('android/app/src/main/AndroidManifest.xml');
  if (!await manifest.exists()) {
    throw StateError('AndroidManifest.xml not found; run flutter create first.');
  }

  var manifestText = await manifest.readAsString();
  const permissions = [
    'android.permission.INTERNET',
    'android.permission.REQUEST_INSTALL_PACKAGES',
  ];
  for (final permission in permissions) {
    final declaration = '<uses-permission android:name="$permission" />';
    if (!manifestText.contains('android:name="$permission"')) {
      final applicationIndex = manifestText.indexOf('<application');
      if (applicationIndex < 0) {
        throw StateError('Android application element was not found.');
      }
      manifestText = manifestText.replaceRange(
        applicationIndex,
        applicationIndex,
        '    $declaration\\n    ',
      );
    }
  }
  final applicationTag = RegExp(r'<application\b[\s\S]*?>');
  final match = applicationTag.firstMatch(manifestText);
  if (match == null) {
    throw StateError('Android application element was not found.');
  }

  var tag = match.group(0)!;
  final backupAttribute = RegExp(r'\sandroid:allowBackup="[^"]*"');
  if (backupAttribute.hasMatch(tag)) {
    tag = tag.replaceFirst(backupAttribute, ' android:allowBackup="false"');
  } else {
    tag = tag.replaceFirst('>', ' android:allowBackup="false">');
  }
  manifestText = manifestText.replaceRange(match.start, match.end, tag);
  await manifest.writeAsString(manifestText);

  final gradleCandidates = <File>[
    File('android/app/build.gradle.kts'),
    File('android/app/build.gradle'),
  ];
  var gradleFilesUpdated = 0;
  for (final file in gradleCandidates) {
    if (!await file.exists()) continue;
    final original = await file.readAsString();
    var updated = original.replaceAllMapped(
      RegExp(r'^(\s*)minSdk\s*=\s*[^\r\n]+', multiLine: true),
      (m) => '${m[1]}minSdk = $requiredMinSdk',
    );
    updated = updated.replaceAllMapped(
      RegExp(r'^(\s*)minSdkVersion\s+[^\r\n]+', multiLine: true),
      (m) => '${m[1]}minSdkVersion $requiredMinSdk',
    );
    if (updated == original) {
      throw StateError('Could not locate minSdk declaration in ${file.path}.');
    }
    await file.writeAsString(updated);
    gradleFilesUpdated++;
  }

  if (gradleFilesUpdated != 1) {
    throw StateError('Expected exactly one app Gradle file, found $gradleFilesUpdated.');
  }

  final verifiedManifest = await manifest.readAsString();
  if (!RegExp(r'<application\b[^>]*android:allowBackup="false"[^>]*>')
      .hasMatch(verifiedManifest)) {
    throw StateError('Android backup protection was not applied.');
  }
  for (final permission in permissions) {
    if (!verifiedManifest.contains('android:name="$permission"')) {
      throw StateError('Required Android permission was not applied: $permission');
    }
  }
  stdout.writeln('Android settings verified: minSdk=$requiredMinSdk, allowBackup=false, update install permissions present.');
}
