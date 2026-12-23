import 'package:html/parser.dart' as html;
import 'package:html/dom.dart' as dom;
import '../../data/mobile_api.dart';

class StoryCardData {
  StoryCardData.fromJson(Map<String, dynamic> data, {Uri? origin})
    : id = data['id'] as int,
      title = data['title'] as String,
      imageUrl = trustedStoryImage(data['imageUrl'], origin: origin);
  final int id;
  final String title;
  final String? imageUrl;
}

/// Only load illustrations served by the app's own web service (signed
/// Storage URLs on the API origin) or by the legacy web storage host; any
/// other address embedded in a story is ignored.
String? trustedStoryImage(Object? value, {Uri? origin}) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.userInfo.isNotEmpty) return null;
  final ownProject =
      origin != null &&
      uri.scheme == origin.scheme &&
      uri.host == origin.host &&
      uri.port == origin.port;
  final legacyHost =
      uri.scheme == 'https' &&
      (uri.host == 'storage.googleapis.com' ||
          uri.host.endsWith('.storage.googleapis.com'));
  return ownProject || legacyHost ? value : null;
}

class StoryParagraph {
  const StoryParagraph(this.text, {this.heading = false});
  final String text;
  final bool heading;
}

/// Render only text blocks. Never load inline media, execute HTML, or follow links.
List<StoryParagraph> storyParagraphs(String source) {
  final document = html.parseFragment(source);
  document
      .querySelectorAll('script,style,iframe,object,embed,img,video,audio')
      .forEach((e) => e.remove());
  final paragraphs = <StoryParagraph>[];
  void walk(dom.Node node) {
    if (node is dom.Element) {
      final tag = node.localName;
      if ([
        'p',
        'h1',
        'h2',
        'h3',
        'h4',
        'h5',
        'h6',
        'li',
        'pre',
      ].contains(tag)) {
        node
            .querySelectorAll('br')
            .forEach((e) => e.replaceWith(dom.Text('\n')));
        final text = node.text.trim();
        if (text.isNotEmpty) {
          paragraphs.add(
            StoryParagraph(
              tag == 'li' ? '• $text' : text,
              heading: tag!.startsWith('h'),
            ),
          );
        }
        return;
      }
    }
    if (node is dom.Text && node.text.trim().isNotEmpty) {
      paragraphs.add(StoryParagraph(node.text.trim()));
    } else {
      for (final child in node.nodes) {
        walk(child);
      }
    }
  }

  walk(document);
  return paragraphs;
}

class StoryLibraryPage {
  StoryLibraryPage.fromJson(Map<String, dynamic> data, {Uri? origin})
    : stories = (data['stories'] as List)
          .map(
            (v) => StoryCardData.fromJson(
              v as Map<String, dynamic>,
              origin: origin,
            ),
          )
          .toList(),
      page = data['page'] as int,
      hasMore = data['hasMore'] as bool;
  final List<StoryCardData> stories;
  final int page;
  final bool hasMore;
}

class StoryDetailData extends StoryCardData {
  StoryDetailData.fromJson(super.data, {super.origin})
    : paragraphs = storyParagraphs(data['html'] as String),
      super.fromJson();
  final List<StoryParagraph> paragraphs;
}

class StoryRepository {
  const StoryRepository(this.api);
  final MobileApi api;
  Future<StoryLibraryPage> library(int childId, int page) async {
    try {
      return StoryLibraryPage.fromJson(
        await api.request(
          'GET',
          '/api/mobile/stories?childId=$childId&page=$page',
        ),
        origin: api.origin,
      );
    } on TypeError {
      throw const ApiException('The story library response is invalid.');
    }
  }

  Future<StoryDetailData> story(int id) async {
    try {
      return StoryDetailData.fromJson(
        await api.request('GET', '/api/mobile/stories/$id'),
        origin: api.origin,
      );
    } on TypeError {
      throw const ApiException('The story response is invalid.');
    }
  }
}
