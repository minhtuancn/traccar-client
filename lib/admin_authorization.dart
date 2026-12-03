/// Local in-memory capability, not a server role or native security boundary.
enum AdminScope { settings, import, password, start, enrollment, logs, policy }

class AdminGrant {
  AdminGrant._(this._owner, this._generation, this.scope, this._expires);
  final Object _owner;
  final int _generation;
  final AdminScope scope;
  final Duration _expires;
  bool _revoked = false;
}

class AdminAuthorization {
  AdminAuthorization({required this.now});
  final Duration Function() now;
  final Object _owner = Object();
  int _generation = 0;
  bool _foreground = true;

  int get generation => _generation;
  bool get foreground => _foreground;

  AdminGrant? issue(AdminScope scope, {required int authenticatedGeneration}) {
    if (!_foreground || authenticatedGeneration != _generation) return null;
    return AdminGrant._(_owner, _generation, scope,
        now() + const Duration(minutes: 3));
  }

  bool valid(AdminGrant? grant, AdminScope scope) => grant != null &&
      identical(grant._owner, _owner) && !grant._revoked &&
      grant.scope == scope && grant._generation == _generation &&
      _foreground && now() < grant._expires;

  Duration remaining(AdminGrant? grant, AdminScope scope) =>
      valid(grant, scope) ? grant!._expires - now() : Duration.zero;

  void require(AdminGrant grant, AdminScope scope, {bool consume = false}) {
    if (!valid(grant, scope)) throw StateError('Local authorization expired');
    if (consume) grant._revoked = true;
  }

  void revoke(AdminGrant? grant) {
    if (grant != null && identical(grant._owner, _owner)) grant._revoked = true;
  }

  void revokeAll() => _generation++;

  void setForeground(bool value) {
    if (_foreground != value) {
      _foreground = value;
      revokeAll();
    }
  }
}
