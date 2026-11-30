enum SpotifyProduct {
  premium,
  free,
  open,
  unknown;

  static SpotifyProduct fromString(String? value) {
    switch (value) {
      case 'premium':
        return SpotifyProduct.premium;
      case 'free':
        return SpotifyProduct.free;
      case 'open':
        return SpotifyProduct.open;
      default:
        return SpotifyProduct.unknown;
    }
  }

  /// The value to send back to JSON. `unknown` serializes as null.
  String? toJson() => this == SpotifyProduct.unknown ? null : name;
}

class SpotifyUserDetails {
  final String id;
  final String? displayName;
  final String? email;
  final String? country;
  final SpotifyProduct product; // "premium", "free", "open"
  final String type;
  final String uri;
  final String href;
  final SpotifyExternalUrls externalUrls;
  final SpotifyFollowers followers;
  final SpotifyExplicitContent? explicitContent;
  final List<SpotifyImage> images;

  SpotifyUserDetails({
    required this.id,
    this.displayName,
    this.email,
    this.country,
    this.product = SpotifyProduct.unknown,
    required this.type,
    required this.uri,
    required this.href,
    required this.externalUrls,
    required this.followers,
    this.explicitContent,
    this.images = const [],
  });

  factory SpotifyUserDetails.fromJson(Map<String, dynamic> json) {
    return SpotifyUserDetails(
      id: json['id'],
      displayName: json['display_name'],
      email: json['email'],
      country: json['country'],
      product: SpotifyProduct.fromString(json['product']),
      type: json['type'],
      uri: json['uri'],
      href: json['href'],
      externalUrls: SpotifyExternalUrls.fromJson(json['external_urls'] ?? {}),
      followers: SpotifyFollowers.fromJson(json['followers'] ?? {}),
      explicitContent:
          json['explicit_content'] != null ? SpotifyExplicitContent.fromJson(json['explicit_content']) : null,
      images: (json['images'] as List<dynamic>? ?? [])
          .map((e) => SpotifyImage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "display_name": displayName,
      "email": email,
      "country": country,
      "product": product.toJson(),
      "type": type,
      "uri": uri,
      "href": href,
      "external_urls": externalUrls.toJson(),
      "followers": followers.toJson(),
      "explicit_content": explicitContent?.toJson(),
      "images": images.map((e) => e.toJson()).toList(),
    };
  }

  SpotifyUserDetails copyWith({
    String? id,
    String? displayName,
    String? email,
    String? country,
    SpotifyProduct? product,
    String? type,
    String? uri,
    String? href,
    SpotifyExternalUrls? externalUrls,
    SpotifyFollowers? followers,
    SpotifyExplicitContent? explicitContent,
    List<SpotifyImage>? images,
  }) {
    return SpotifyUserDetails(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      country: country ?? this.country,
      product: product ?? this.product,
      type: type ?? this.type,
      uri: uri ?? this.uri,
      href: href ?? this.href,
      externalUrls: externalUrls ?? this.externalUrls,
      followers: followers ?? this.followers,
      explicitContent: explicitContent ?? this.explicitContent,
      images: images ?? this.images,
    );
  }

  bool get isPremium => product == SpotifyProduct.premium;
}

class SpotifyExternalUrls {
  final String? spotify;

  SpotifyExternalUrls({this.spotify});

  factory SpotifyExternalUrls.fromJson(Map<String, dynamic> json) => SpotifyExternalUrls(spotify: json['spotify']);

  Map<String, dynamic> toJson() => {"spotify": spotify};
}

class SpotifyFollowers {
  final String? href; // always null in the current API
  final int total;

  SpotifyFollowers({this.href, this.total = 0});

  factory SpotifyFollowers.fromJson(Map<String, dynamic> json) =>
      SpotifyFollowers(href: json['href'], total: json['total'] ?? 0);

  Map<String, dynamic> toJson() => {"href": href, "total": total};
}

class SpotifyExplicitContent {
  final bool filterEnabled;
  final bool filterLocked;

  SpotifyExplicitContent({
    required this.filterEnabled,
    required this.filterLocked,
  });

  factory SpotifyExplicitContent.fromJson(Map<String, dynamic> json) => SpotifyExplicitContent(
        filterEnabled: json['filter_enabled'] ?? false,
        filterLocked: json['filter_locked'] ?? false,
      );

  Map<String, dynamic> toJson() => {
        "filter_enabled": filterEnabled,
        "filter_locked": filterLocked,
      };
}

class SpotifyImage {
  final String url;
  final int? height;
  final int? width;

  SpotifyImage({required this.url, this.height, this.width});

  factory SpotifyImage.fromJson(Map<String, dynamic> json) => SpotifyImage(
        url: json['url'],
        height: json['height'],
        width: json['width'],
      );

  Map<String, dynamic> toJson() => {
        "url": url,
        "height": height,
        "width": width,
      };
}
