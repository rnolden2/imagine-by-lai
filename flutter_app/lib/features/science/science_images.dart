import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/mobile_api.dart';
import '../stories/story.dart' show trustedStoryImage;

enum ScienceImageKind {
  experiment('experiment', 'Experiment picture'),
  supplies('supplies', 'Supplies picture');

  const ScienceImageKind(this.id, this.label);
  final String id, label;
  static ScienceImageKind? parse(Object? value) =>
      values.where((kind) => kind.id == value).firstOrNull;
}

class ScienceImage {
  const ScienceImage({
    required this.activityId,
    required this.kind,
    required this.status,
    this.url,
    this.errorCode,
  });
  final String activityId;
  final ScienceImageKind kind;
  final String status;
  final String? url;
  final String? errorCode;
  bool get pending => status == 'pending';
  bool get failed => status == 'failed';
  bool get ready => status == 'ready' && url != null;
}

/// Pictures for the science activities, shared by the list and detail screens.
///
/// Pictures are painted on the server after a parent asks for one; this store
/// polls while any picture is pending and only while a science screen is open.
class ScienceImages extends ChangeNotifier {
  ScienceImages(this.api, {this.pollInterval = const Duration(seconds: 4)});
  final MobileApi api;
  final Duration pollInterval;
  final Map<String, ScienceImage> _images = {};
  bool _loaded = false, _busy = false, _disposed = false;
  int _watchers = 0;
  Timer? _timer;
  String? error;

  bool get loaded => _loaded;
  static String _key(String activityId, String kind) => '$activityId/$kind';
  ScienceImage? of(String activityId, ScienceImageKind kind) =>
      _images[_key(activityId, kind.id)];
  bool get anyPending => _images.values.any((image) => image.pending);

  /// A screen that shows pictures is open; loads once and keeps polling.
  void attach() {
    _watchers++;
    if (!_loaded && !_busy) {
      refresh();
    } else {
      _schedule();
    }
  }

  void detach() {
    _watchers = _watchers <= 1 ? 0 : _watchers - 1;
    if (_watchers == 0) _timer?.cancel();
  }

  Future<void> refresh() async {
    if (_busy || _disposed) return;
    _busy = true;
    try {
      final data = await api.request('GET', '/api/mobile/science/images');
      final next = <String, ScienceImage>{};
      for (final raw in data['images'] as List? ?? const []) {
        final image = _parse(raw);
        if (image != null) next[_key(image.activityId, image.kind.id)] = image;
      }
      _images
        ..clear()
        ..addAll(next);
      _loaded = true;
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      _busy = false;
      if (!_disposed) {
        notifyListeners();
        _schedule();
      }
    }
  }

  /// Asks the server to paint a picture. Throws [ApiException] on refusal.
  Future<void> request(String activityId, ScienceImageKind kind) async {
    final data = await api.request(
      'POST',
      '/api/mobile/science/images',
      body: {'activityId': activityId, 'kind': kind.id},
    );
    final image = _parse(data['image']);
    if (image != null) {
      _images[_key(image.activityId, image.kind.id)] = image;
      notifyListeners();
    }
    _schedule();
  }

  ScienceImage? _parse(Object? raw) {
    if (raw is! Map) return null;
    final kind = ScienceImageKind.parse(raw['kind']);
    final id = raw['activityId'], status = raw['status'];
    if (kind == null || id is! String || status is! String) return null;
    return ScienceImage(
      activityId: id,
      kind: kind,
      status: status,
      url: trustedStoryImage(raw['url'], origin: api.origin),
      errorCode: raw['errorCode'] as String?,
    );
  }

  void _schedule() {
    _timer?.cancel();
    if (_watchers > 0 && anyPending && !_disposed) {
      _timer = Timer(pollInterval, refresh);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
