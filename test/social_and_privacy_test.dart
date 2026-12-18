import 'package:flutter_test/flutter_test.dart';
import 'package:ps_tracker/models/profile.dart';
import 'package:ps_tracker/providers/social_provider.dart';

void main() {
  group('Friend Request Logic', () {
    test('Rejects self-directed friend request', () {
      final result = SocialController.validateFriendRequest(
        currentUserId: 'user-a',
        targetUserId: 'user-a',
        friendIds: const {},
        pendingOtherUserIds: const {},
        blockedUserIds: const {},
      );
      expect(result.allowed, isFalse);
    });

    test('Rejects duplicate pending friend request', () {
      final result = SocialController.validateFriendRequest(
        currentUserId: 'user-a',
        targetUserId: 'user-b',
        friendIds: const {},
        pendingOtherUserIds: const {'user-b'},
        blockedUserIds: const {},
      );
      expect(result.allowed, isFalse);
    });

    test('Rejects request to existing friend or blocked user', () {
      final alreadyFriend = SocialController.validateFriendRequest(
        currentUserId: 'user-a',
        targetUserId: 'user-b',
        friendIds: const {'user-b'},
        pendingOtherUserIds: const {},
        blockedUserIds: const {},
      );
      expect(alreadyFriend.allowed, isFalse);

      final blocked = SocialController.validateFriendRequest(
        currentUserId: 'user-a',
        targetUserId: 'user-c',
        friendIds: const {},
        pendingOtherUserIds: const {},
        blockedUserIds: const {'user-c'},
      );
      expect(blocked.allowed, isFalse);
    });

    test('Allows valid friend request', () {
      final ok = SocialController.validateFriendRequest(
        currentUserId: 'user-a',
        targetUserId: 'user-b',
        friendIds: const {},
        pendingOtherUserIds: const {},
        blockedUserIds: const {},
      );
      expect(ok.allowed, isTrue);
    });
  });

  group('Privacy Rules', () {
    test('New profile privacy defaults to public', () {
      const privacy = PrivacySettings(userId: 'u1');
      expect(privacy.isProfilePublic, isTrue);
      expect(
        privacy.canViewerAccess(
          isOwner: false,
          isFriend: false,
          isBlocked: false,
          section: 'library',
        ),
        isTrue,
      );
    });

    test('Private profile blocks strangers while allowing accepted friends', () {
      const privacy = PrivacySettings(
        userId: 'u1',
        isProfilePublic: false,
        allowFriendsWhenPrivate: true,
        showLibrary: true,
        showReviews: false,
      );

      expect(
        privacy.canViewerAccess(
          isOwner: false,
          isFriend: false,
          isBlocked: false,
          section: 'library',
        ),
        isFalse,
      );
      expect(
        privacy.canViewerAccess(
          isOwner: false,
          isFriend: true,
          isBlocked: false,
          section: 'library',
        ),
        isTrue,
      );
      expect(
        privacy.canViewerAccess(
          isOwner: false,
          isFriend: true,
          isBlocked: false,
          section: 'reviews',
        ),
        isFalse,
      );
    });

    test('Blocked viewer is always denied even on public profile', () {
      const privacy = PrivacySettings(userId: 'u1', isProfilePublic: true);
      expect(
        privacy.canViewerAccess(
          isOwner: false,
          isFriend: false,
          isBlocked: true,
          section: 'profile',
        ),
        isFalse,
      );
      expect(
        privacy.canViewerAccess(
          isOwner: true,
          isFriend: false,
          isBlocked: false,
          section: 'reviews',
        ),
        isTrue,
      );
    });
  });
}
