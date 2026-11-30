/// Managed app configuration is not an authorization boundary by itself.
/// Until the field-policy engine and verified MDM ownership are available,
/// do not automatically mutate local GPS settings from managed payloads.
class ManagedConfigService {
  static Future<void> init() async {}
}
