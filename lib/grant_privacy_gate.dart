import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Build protected content only while its grant is valid. Expiry or
/// invalidation removes the entire protected subtree, including a nested
/// navigator and its dialog routes. This is a UI boundary, not OS security.
class GrantPrivacyGate extends StatefulWidget {
  const GrantPrivacyGate({
    super.key,
    required this.changes,
    required this.remaining,
    required this.unlocked,
    required this.locked,
  });

  final Listenable changes;
  final Duration Function() remaining;
  final WidgetBuilder unlocked;
  final WidgetBuilder locked;

  @override
  State<GrantPrivacyGate> createState() => _GrantPrivacyGateState();
}

class _GrantPrivacyGateState extends State<GrantPrivacyGate> {
  Timer? _expiry;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_changed);
    _arm();
  }

  @override
  void didUpdateWidget(GrantPrivacyGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.changes != oldWidget.changes) {
      oldWidget.changes.removeListener(_changed);
      widget.changes.addListener(_changed);
    }
    _arm();
  }

  void _arm() {
    _expiry?.cancel();
    final remaining = widget.remaining();
    if (remaining > Duration.zero) {
      _expiry = Timer(remaining, _changed);
    }
  }

  void _changed() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      if (_scheduled) return;
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        if (mounted) _changed();
      });
      return;
    }
    _arm();
    setState(() {});
  }

  @override
  void dispose() {
    _expiry?.cancel();
    widget.changes.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.remaining() > Duration.zero
      ? widget.unlocked(context)
      : widget.locked(context);
}
