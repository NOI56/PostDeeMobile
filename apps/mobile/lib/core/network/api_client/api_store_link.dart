part of '../postdee_api_client.dart';

class LinkInBioLinkResult {
  const LinkInBioLinkResult(
      {required this.id,
      required this.title,
      required this.url,
      this.category = '',
      this.icon = 'auto',
      this.font,
      this.textColor,
      this.buttonColor});
  final String id;
  final String title;
  final String url;
  final String category;
  final String icon;
  final String? font;
  final String? textColor;
  final String? buttonColor;
  Map<String, Object?> toJson() {
    try {
      validateLinkInBioLinkOptions(
          category: category,
          icon: icon,
          font: font,
          textColor: textColor,
          buttonColor: buttonColor);
    } on FormatException {
      throw const ApiException('Link in Bio contains invalid link styles');
    }
    return {
      'id': id,
      'title': title,
      'url': url,
      if (category.trim().isNotEmpty) 'category': category,
      if (icon != 'auto') 'icon': icon,
      if (font != null) 'font': font,
      if (textColor != null) 'textColor': textColor,
      if (buttonColor != null) 'buttonColor': buttonColor
    };
  }

  factory LinkInBioLinkResult.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final title = json['title'];
    final url = json['url'];
    if (id is! String ||
        id.trim().isEmpty ||
        id.length > 80 ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 80 ||
        url is! String ||
        url.length > 2048 ||
        RegExp(r'\s').hasMatch(url)) {
      throw const ApiException('Link in Bio response contains invalid links');
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.isAbsolute ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        !const {'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty) {
      throw const ApiException('Link in Bio response contains an unsafe URL');
    }
    for (final key in const [
      'category',
      'icon',
      'font',
      'textColor',
      'buttonColor'
    ]) {
      if (json.containsKey(key) && json[key] is! String) {
        throw const ApiException(
            'Link in Bio response contains invalid link styles');
      }
    }
    final link = LinkInBioLinkResult(
        id: id,
        title: title,
        url: url,
        category: json['category'] as String? ?? '',
        icon: json['icon'] as String? ?? 'auto',
        font: json['font'] as String?,
        textColor: json['textColor'] as String?,
        buttonColor: json['buttonColor'] as String?);
    link.toJson();
    return link;
  }
}

class LinkInBioProfileResult {
  const LinkInBioProfileResult({
    required this.storeName,
    required this.slug,
    required this.links,
    required this.isPublished,
    required this.updatedAt,
    this.publishedAt,
    this.publicPath,
    this.publicUrl,
    this.appearance = const LinkInBioAppearance(),
  });
  final String storeName;
  final String slug;
  final List<LinkInBioLinkResult> links;
  final bool isPublished;
  final DateTime? publishedAt;
  final DateTime updatedAt;
  final String? publicPath;
  final Uri? publicUrl;
  final LinkInBioAppearance appearance;

  factory LinkInBioProfileResult.fromJson(Map<String, Object?> json,
      {required Uri apiBaseUri,
      String publicStoreLinkHost = AppConfig.publicStoreLinkHost}) {
    final name = json['storeName'];
    final slug = json['slug'];
    final rawLinks = json['links'];
    final published = json['isPublished'];
    final updatedAt = json['updatedAt'] is String
        ? DateTime.tryParse(json['updatedAt'] as String)
        : null;
    final publishedAt = json['publishedAt'] is String
        ? DateTime.tryParse(json['publishedAt'] as String)
        : null;
    final path = json['publicPath'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 80 ||
        slug is! String ||
        slug.length < 3 ||
        slug.length > 40 ||
        !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(slug) ||
        rawLinks is! List ||
        rawLinks.isEmpty ||
        rawLinks.length > 50 ||
        published is! bool ||
        updatedAt == null ||
        (published && (publishedAt == null || path != '/p/$slug')) ||
        (!published && path != null) ||
        !const {'http', 'https'}.contains(apiBaseUri.scheme) ||
        apiBaseUri.host.isEmpty ||
        apiBaseUri.userInfo.isNotEmpty) {
      throw const ApiException('Link in Bio response is incomplete or unsafe');
    }
    final links = rawLinks.map((item) {
      if (item is! Map<String, Object?>) {
        throw const ApiException('Link in Bio response contains invalid links');
      }
      return LinkInBioLinkResult.fromJson(item);
    }).toList(growable: false);
    if (links.map((link) => link.id).toSet().length != links.length) {
      throw const ApiException('Link in Bio response contains duplicate links');
    }
    var appearance = const LinkInBioAppearance();
    if (json.containsKey('appearance')) {
      final rawAppearance = json['appearance'];
      if (rawAppearance is! Map<String, Object?>) {
        throw const ApiException(
            'Link in Bio response contains invalid appearance');
      }
      try {
        appearance = LinkInBioAppearance.fromJson(rawAppearance);
      } on FormatException {
        throw const ApiException(
            'Link in Bio response contains invalid appearance');
      }
    }
    if (appearance.featuredLinkId != null &&
        !links.any((link) => link.id == appearance.featuredLinkId)) {
      throw const ApiException(
          'Link in Bio response references an unknown featured link');
    }
    final apiPublicUrl =
        published ? Uri.parse(apiBaseUri.origin).resolve(path as String) : null;
    return LinkInBioProfileResult(
      storeName: name,
      slug: slug,
      links: links,
      isPublished: published,
      updatedAt: updatedAt,
      publishedAt: publishedAt,
      publicPath: path as String?,
      publicUrl: apiPublicUrl == null
          ? null
          : _trustedPublicUrl(json['publicUrl'],
                  slug: slug,
                  apiPublicUrl: apiPublicUrl,
                  publicStoreLinkHost: publicStoreLinkHost) ??
              apiPublicUrl,
      appearance: appearance,
    );
  }

  static final _publicStoreLinkHostPattern = RegExp(
      r'^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$');

  // Newer servers may also send a full `publicUrl` on the short store-link
  // host. It is shown only when it is exactly one of the expected addresses
  // for this slug; any other value is ignored and the verified API-host link
  // above is shown instead, so a server on a host this build does not know
  // still leaves the store link working.
  static Uri? _trustedPublicUrl(Object? raw,
      {required String slug,
      required Uri apiPublicUrl,
      required String publicStoreLinkHost}) {
    if (raw is! String) return null;
    final host = publicStoreLinkHost;
    final trusted = <String>{
      apiPublicUrl.toString(),
      if (_publicStoreLinkHostPattern.hasMatch(host)) ...[
        'https://$host/$slug',
        'https://$host/p/$slug',
      ],
    };
    return trusted.contains(raw) ? Uri.parse(raw) : null;
  }
}
