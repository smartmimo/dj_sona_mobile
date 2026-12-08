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
  final String? socialHandle;
  final String? email;
  final List<SpotifyImage> images;

  SpotifyUserDetails({
    required this.id,
    this.displayName,
    this.socialHandle,
    this.email,
    this.images = const [],
  });

  factory SpotifyUserDetails.fromJson(Map<String, dynamic> json) {
    return SpotifyUserDetails(
      id: json['id'],
      displayName: json['display_name'],
      socialHandle: json['social_handle'],
      email: json['email'],
      images: (json['images'] as List<dynamic>? ?? []).map((e) => SpotifyImage.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "display_name": displayName,
      "email": email,
      "images": images.map((e) => e.toJson()).toList(),
    };
  }

  SpotifyUserDetails copyWith({
    String? id,
    String? displayName,
    String? email,
    List<SpotifyImage>? images,
  }) {
    return SpotifyUserDetails(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      images: images ?? this.images,
    );
  }
}

class SpotifyFollowers {
  final String? href; // always null in the current API
  final int total;

  SpotifyFollowers({this.href, this.total = 0});

  factory SpotifyFollowers.fromJson(Map<String, dynamic> json) => SpotifyFollowers(href: json['href'], total: json['total'] ?? 0);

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
