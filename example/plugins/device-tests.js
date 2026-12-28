/**
 * Test hooks for the SpotCheck device tests, in the native projects that `expo prebuild` generates:
 *
 *   SS_DEVICE_TESTS=true npx expo prebuild
 *
 * Without the variable this plugin changes nothing.
 */
const { readFileSync } = require('fs');
const { join } = require('path');
const { AndroidConfig, withAppBuildGradle, withAppDelegate, withGradleProperties, withInfoPlist, withPodfileProperties } = require('expo/config-plugins');

/** Replaces text that must be there, so that a changed Expo template fails the prebuild instead of losing a hook. */
const replace = (contents, from, to) => {
  if (!contents.match(from)) throw new Error(`device-tests plugin: ${from} was not found in the generated file`);
  return contents.replace(from, to);
};

/** Launch arguments (-ss_email x) reach the app as its launch link; its output, window size and offline switch go through files. */
const withIosHooks = (config) => withAppDelegate(config, (mod) => {
  let { contents } = mod.modResults;
  contents = replace(contents, /( +)let delegate = ReactNativeDelegate\(\)/, (line, indent) => [
    'e2eCaptureLogs(); e2eWriteWindow(); e2eInstallOffline() // test hooks',
    'var launchOptions = launchOptions ?? [:]',
    'if let link = e2eLink() { launchOptions[.url] = link }',
    line.trim(),
  ].map((text) => indent + text).join('\n'));
  // A build with FORCE_BUNDLING=1 has the JavaScript inside and needs no Metro.
  contents = replace(contents, /return (RCTBundleURLProvider\.sharedSettings\(\)\.jsBundleURL\(.*\))/, 'return Bundle.main.url(forResource: "main", withExtension: "jsbundle") ?? $1');
  mod.modResults.contents = `${contents}\n${readFileSync(join(__dirname, 'device-tests.swift'), 'utf8')}`;
  return mod;
});

/** The debug APK bundles the JavaScript, so that it runs without Metro. */
const withBundledJs = (config) => withAppBuildGradle(config, (mod) => {
  mod.modResults.contents = replace(mod.modResults.contents, /\nreact \{\n/, '\nreact {\n    debuggableVariants = []\n');
  return mod;
});

/** The old architecture builds without the C++ toolchain. */
const withOldArchitecture = (config) => withPodfileProperties(withGradleProperties(config, (mod) => {
  mod.modResults = mod.modResults.filter((item) => item.key !== 'newArchEnabled').concat({ type: 'property', key: 'newArchEnabled', value: 'false' });
  return mod;
}), (mod) => { mod.modResults.newArchEnabled = 'false'; return mod; });

/** The voice and photo questions ask for these. */
const withPermissions = (config) => withInfoPlist(
  AndroidConfig.Permissions.withPermissions(config, ['CAMERA', 'RECORD_AUDIO', 'MODIFY_AUDIO_SETTINGS'].map((name) => `android.permission.${name}`)),
  (mod) => {
    mod.modResults.NSMicrophoneUsageDescription ??= 'We need access to your microphone to record your answers.';
    return mod;
  },
);

module.exports = (config) => (process.env.SS_DEVICE_TESTS === 'true'
  ? [withIosHooks, withBundledJs, withOldArchitecture, withPermissions].reduce((changed, plugin) => plugin(changed), config)
  : config);
