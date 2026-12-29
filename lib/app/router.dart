import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/app/shell.dart';
import 'package:kk_music/features/detail/album_detail_page.dart';
import 'package:kk_music/features/detail/artist_detail_page.dart';
import 'package:kk_music/features/detail/folder_songs_page.dart';
import 'package:kk_music/features/detail/playlist_detail_page.dart';
import 'package:kk_music/features/library/library_page.dart';
import 'package:kk_music/features/player/player_page.dart';
import 'package:kk_music/features/scan/scan_page.dart';
import 'package:kk_music/features/search/search_page.dart';
import 'package:kk_music/features/settings/folder_settings_page.dart';
import 'package:kk_music/features/settings/hidden_songs_page.dart';
import 'package:kk_music/features/settings/settings_page.dart';

CustomTransitionPage<void> _fadePage<T>(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, widget) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: widget,
        ),
      );
    },
  );
}

/// 播放页：从底部滑起，像"展开"迷你播放条。
CustomTransitionPage<void> _playerPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    transitionsBuilder: (context, animation, secondaryAnimation, widget) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.12),
            end: Offset.zero,
          ).animate(curved),
          child: widget,
        ),
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/library',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const LibraryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/search',
                builder: (context, state) => const SearchPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/player',
        pageBuilder: (context, state) => _playerPage(state, const PlayerPage()),
      ),
      GoRoute(
        path: '/scan',
        pageBuilder: (context, state) => _fadePage(state, const ScanPage()),
      ),
      GoRoute(
        path: '/hidden',
        pageBuilder: (context, state) =>
            _fadePage(state, const HiddenSongsPage()),
      ),
      GoRoute(
        path: '/folders',
        pageBuilder: (context, state) =>
            _fadePage(state, const FolderSettingsPage()),
      ),
      GoRoute(
        path: '/album',
        pageBuilder: (context, state) {
          final params = state.uri.queryParameters;
          return _fadePage(
            state,
            AlbumDetailPage(
              albumId: params['albumId'] ?? '',
              name: params['name'] ?? '专辑',
            ),
          );
        },
      ),
      GoRoute(
        path: '/artist',
        pageBuilder: (context, state) {
          final params = state.uri.queryParameters;
          return _fadePage(
            state,
            ArtistDetailPage(name: params['name'] ?? '歌手'),
          );
        },
      ),
      GoRoute(
        path: '/folder',
        pageBuilder: (context, state) {
          final params = state.uri.queryParameters;
          return _fadePage(
            state,
            FolderSongsPage(
              path: params['path'] ?? '',
              name: params['name'] ?? '文件夹',
            ),
          );
        },
      ),
      GoRoute(
        path: '/playlist/:id',
        pageBuilder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          final name = state.uri.queryParameters['name'] ?? '歌单';
          return _fadePage(
            state,
            PlaylistDetailPage(playlistId: id, name: name),
          );
        },
      ),
    ],
  );
});
