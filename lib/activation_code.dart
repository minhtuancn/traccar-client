/// Enrollment QR payload is the exact opaque 43-character code issued by
/// the existing provisioning service. No URI, identity or server override.
class ActivationCode {
  static final _pattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

  static String? parse(String? raw) {
    if (raw == null || raw.length != 43 || !_pattern.hasMatch(raw)) {
      return null;
    }
    return raw;
  }
}
