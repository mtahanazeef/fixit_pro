import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fixit_pro/admin/application/admin_controller.dart';
import 'package:fixit_pro/admin/features/categories/admin_categories_screen.dart';
import 'package:fixit_pro/admin/features/shell/admin_shell.dart';
import 'package:fixit_pro/admin/features/users/admin_users_screen.dart';
import 'package:fixit_pro/admin/router/admin_redirect.dart';
import 'package:fixit_pro/core/admin/admin_models.dart';
import 'package:fixit_pro/core/admin/admin_providers.dart';
import 'package:fixit_pro/core/auth/auth_session.dart';
import 'package:fixit_pro/core/models/user_role.dart';

import 'admin_fakes.dart';

AsyncValue<AuthSession> _s(AuthSession s) => AsyncValue.data(s);

const _admin = AuthSession(uid: 'a1', emailVerified: true, role: UserRole.admin);

void main() {
  group('adminRedirect', () {
    test('waits while the session is loading', () {
      expect(adminRedirect(session: const AsyncValue.loading(), location: '/'), '/loading');
      expect(adminRedirect(session: const AsyncValue.loading(), location: '/loading'), isNull);
    });

    test('signed out or errored goes to login', () {
      expect(adminRedirect(session: _s(AuthSession.signedOut), location: '/users'), '/login');
      expect(adminRedirect(session: _s(AuthSession.signedOut), location: '/login'), isNull);
      expect(
        adminRedirect(session: AsyncValue.error(StateError('x'), StackTrace.empty), location: '/'),
        '/login',
      );
    });

    test('customers, providers and role-less accounts never get in', () {
      for (final role in [UserRole.customer, UserRole.provider, null]) {
        final session = AuthSession(uid: 'u', emailVerified: true, role: role);
        expect(adminRedirect(session: _s(session), location: '/users'), '/login');
      }
    });

    test('an admin reaches every page but not login or loading', () {
      for (final path in ['/', '/providers', '/providers/p1', '/users', '/bookings', '/categories']) {
        expect(adminRedirect(session: _s(_admin), location: path), isNull);
      }
      expect(adminRedirect(session: _s(_admin), location: '/login'), '/');
      expect(adminRedirect(session: _s(_admin), location: '/loading'), '/');
    });
  });

  test('the side menu highlights the right entry', () {
    expect(selectedIndexFor('/'), 0);
    expect(selectedIndexFor('/providers'), 1);
    expect(selectedIndexFor('/providers/p1'), 1);
    expect(selectedIndexFor('/users'), 2);
    expect(selectedIndexFor('/bookings/b1'), 3);
    expect(selectedIndexFor('/categories'), 4);
    expect(selectedIndexFor('/complaints'), 5);
    expect(selectedIndexFor('/nowhere'), 0);
  });

  group('models', () {
    test('AdminUser.fromMap reads a user', () {
      final u = AdminUser.fromMap('u1', {
        'fullName': 'Sara', 'email': 's@x.com', 'phone': '0300', 'role': 'provider',
        'isActive': false, 'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
      });
      expect(u.role, UserRole.provider);
      expect(u.isActive, isFalse);
      expect(u.createdAt, DateTime(2026, 12, 1));
    });

    test('AdminUser.fromMap survives bad data; only false suspends', () {
      final u = AdminUser.fromMap('u2', {'fullName': 5, 'role': 'wizard', 'isActive': 'no'});
      expect(u.fullName, '(no name)');
      expect(u.role, isNull);
      expect(u.isActive, isTrue);
      expect(AdminUser.fromMap('u3', {'role': 'admin'}).isAdmin, isTrue);
    });

    test('AdminCategory.fromMap', () {
      final c = AdminCategory.fromMap('plumbing', {'name': 'Plumbing', 'sortOrder': 2, 'isActive': false});
      expect((c.name, c.sortOrder, c.isActive), ('Plumbing', 2, false));
      final bad = AdminCategory.fromMap('x', {});
      expect((bad.name, bad.sortOrder, bad.isActive), ('x', 0, true));
    });
  });

  group('filterUsers', () {
    final all = [ali, sara, suspended, root];

    test('by role', () {
      expect(filterUsers(all, UserRole.customer, '').map((u) => u.uid), ['c1', 'c2']);
      expect(filterUsers(all, UserRole.provider, '').map((u) => u.uid), ['p1']);
      expect(filterUsers(all, null, ''), hasLength(4));
    });

    test('by name, email or phone, ignoring case', () {
      expect(filterUsers(all, null, 'SARA').map((u) => u.uid), ['p1']);
      expect(filterUsers(all, null, 'zain@').map((u) => u.uid), ['c2']);
      expect(filterUsers(all, null, '0311').map((u) => u.uid), ['c1']);
      expect(filterUsers(all, UserRole.customer, 'sara'), isEmpty);
    });
  });

  group('category form checks', () {
    test('id', () {
      for (final ok in ['ac-repair', 'plumbing', 'a1', 'x-y-z']) {
        expect(validateCategoryId(ok), isNull, reason: ok);
      }
      for (final bad in ['', 'a', 'AC', 'ac repair', '-x', 'x-', 'a--b', 'a/b', 'x' * 41]) {
        expect(validateCategoryId(bad), isNotNull, reason: bad);
      }
    });

    test('name and order', () {
      expect(validateCategoryName('AC'), isNull);
      expect(validateCategoryName('A'), isNotNull);
      expect(validateCategoryName('x' * 41), isNotNull);
      expect(validateCategoryOrder('0'), isNull);
      expect(validateCategoryOrder('999'), isNull);
      for (final bad in ['', '-1', '1000', 'a', '1.5']) {
        expect(validateCategoryOrder(bad), isNotNull, reason: bad);
      }
    });
  });

  group('AdminActionsController', () {
    late FakeAdminRepository repo;
    late ProviderContainer container;

    setUp(() {
      repo = FakeAdminRepository();
      container = ProviderContainer(
        overrides: [adminRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      container.listen(adminActionsControllerProvider, (_, _) {});
    });

    AdminActionsController controller() =>
        container.read(adminActionsControllerProvider.notifier);

    test('review sends the decision and trims the reason', () async {
      expect(await controller().reviewProvider('p1', approve: false, reason: '  Blurry CNIC photo  '), isTrue);
      expect((repo.reviewedId, repo.reviewApprove, repo.reviewReason), ('p1', false, 'Blurry CNIC photo'));
      expect(await controller().reviewProvider('p1', approve: true), isTrue);
      expect(repo.reviewApprove, isTrue);
    });

    test('suspend and restore', () async {
      await controller().setUserActive('c1', active: false);
      expect((repo.activeUid, repo.activeValue), ('c1', false));
    });

    test('saveCategory trims id and name', () async {
      await controller().saveCategory(
        id: ' ac-repair ', name: ' AC Repair ', sortOrder: 3, isActive: true, isNew: true);
      expect(repo.savedCategory, {
        'id': 'ac-repair', 'name': 'AC Repair', 'sortOrder': 3, 'isActive': true, 'isNew': true,
      });
    });

    test('server refusals are shown, other errors are generic', () async {
      repo.error = FirebaseFunctionsException(
        message: 'You cannot suspend your own account.', code: 'failed-precondition');
      expect(await controller().setUserActive('a1', active: false), isFalse);
      expect(container.read(adminActionsControllerProvider).errorMessage,
          'You cannot suspend your own account.');

      repo.error = StateError('boom');
      await controller().setUserActive('c1', active: false);
      expect(container.read(adminActionsControllerProvider).errorMessage, contains('went wrong'));
      expect(container.read(adminActionsControllerProvider).isBusy, isFalse);
    });

    test('adminErrorMessage covers the codes', () {
      String m(String code) =>
          adminErrorMessage(FirebaseFunctionsException(message: 'Server text', code: code));
      expect(m('already-exists'), 'Server text');
      expect(m('permission-denied'), 'Server text');
      expect(m('unauthenticated'), 'Please sign in again.');
      expect(m('unavailable'), contains('Cannot reach'));
      expect(m('internal'), contains('went wrong'));
    });
  });
}
