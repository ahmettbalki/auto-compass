import 'dart:async';

import 'package:auto_compass/account/account_api.dart';
import 'package:auto_compass/account/account_controller.dart';
import 'package:auto_compass/account/session_store.dart';
import 'package:auto_compass/garage/garage_api.dart';
import 'package:auto_compass/garage/garage_controller.dart';
import 'package:auto_compass/garage/vehicle_selection_store.dart';
import 'package:flutter_test/flutter_test.dart';

class GarageFakeAccountApi implements AccountApi {
  String owner = 'owner';
  int refreshes = 0;
  String? refreshFailure;
  @override
  Uri get baseUri => Uri.parse('https://example.invalid');
  @override
  Future<Map<String, dynamic>> post(
    String action,
    Map<String, Object?> body, {
    String? access,
  }) async {
    if (action == 'refresh') refreshes++;
    if (action == 'refresh' && refreshFailure != null) {
      throw AccountFailure(refreshFailure!);
    }
    return {
      'accountId': owner,
      'accessToken': '$owner-$refreshes',
      'refreshToken': 'refresh',
      'revocationToken': 'revoke',
      'inactiveAt': DateTime.now()
          .toUtc()
          .add(const Duration(days: 30))
          .toIso8601String(),
    };
  }
}

class GarageMemorySession implements SessionStore {
  Map<String, dynamic> value = {};
  @override
  Future<Map<String, dynamic>> read() async => value;
  @override
  Future<void> write(Map<String, dynamic> state) async => value = state;
  @override
  Future<void> erase(List<String> pending) async =>
      value = {'pending': pending};
}

class GarageMemorySelection implements VehicleSelectionStore {
  bool reject = false;
  bool rejectClear = false;
  final writeStarted = Completer<void>();
  Completer<void>? releaseWrite;
  int clears = 0;
  final values = <String, String>{};
  @override
  Future<String?> read(String accountId) async => values[accountId];
  @override
  Future<void> write(String accountId, String vehicleId) async {
    if (releaseWrite != null) {
      if (!writeStarted.isCompleted) writeStarted.complete();
      await releaseWrite!.future;
    }
    if (reject) throw StateError('write failed');
    values[accountId] = vehicleId;
  }

  @override
  Future<void> clear(String accountId) async {
    clears++;
    if (rejectClear) throw StateError('delete failed');
    values.remove(accountId);
  }
}

class GarageFakeApi implements GarageApi {
  final vehicles = <Map<String, dynamic>>[];
  Completer<void>? wait;
  String? failure;
  int creates = 0;
  @override
  Uri get baseUri => Uri.parse('https://example.invalid');
  @override
  Future<List<Map<String, dynamic>>> list(String access) async {
    await wait?.future;
    if (failure != null) throw AccountFailure(failure!);
    return List.of(vehicles);
  }

  @override
  Future<Map<String, dynamic>> create(
    String access,
    Map<String, Object?> body,
  ) async {
    creates++;
    await wait?.future;
    if (failure != null) throw AccountFailure(failure!);
    final vehicle = <String, dynamic>{
      'id': 'vehicle-$creates',
      'brand': body['brand'],
      'model': body['model'],
      'modelYear': body['modelYear'],
      'fuelType': body['fuelType'],
      'priceCents': body['priceCents'],
    };
    vehicles.add(vehicle);
    return vehicle;
  }
}

Future<AccountController> signedInGarageAccount() async {
  final account = AccountController(
    GarageFakeAccountApi(),
    GarageMemorySession(),
  );
  await account.submit('login', {
    'email': 'owner@example.com',
    'password': 'test',
  });
  return account;
}

void main() {
  GarageFakeApi twoVehicles() => GarageFakeApi()
    ..vehicles.addAll([
      {'id': 'first'},
      {'id': 'second'},
    ]);

  test(
    'logout queues deletion behind a write and before the next login read',
    () async {
      final account = await signedInGarageAccount();
      final store = GarageMemorySelection();
      final api = twoVehicles();
      final garage = GarageController(account, api, store);
      await garage.load();
      store.releaseWrite = Completer<void>();
      final writing = garage.select('second');
      await store.writeStarted.future;
      await account.logout();
      expect(garage.selectedId, isNull);
      expect(garage.vehicles, isEmpty);
      expect(store.clears, 0);
      garage.dispose();
      await account.submit('login', {});
      final next = GarageController(account, api, store);
      final loading = next.load();
      store.releaseWrite!.complete();
      await Future.wait([writing, loading]);
      expect(store.clears, 1);
      expect(next.selectedId, 'first');
      expect(store.values['owner'], 'first');
      next.dispose();
      account.dispose();
    },
  );

  test(
    'failed delete invalidates the stored id without touching another account',
    () async {
      final account = await signedInGarageAccount();
      final store = GarageMemorySelection()..rejectClear = true;
      store.values.addAll({'owner': 'second', 'other': 'private'});
      final garage = GarageController(account, twoVehicles(), store);
      await garage.load();
      expect(garage.selectedId, 'second');
      await account.logout();
      expect(await AccountSelection(store, 'owner').read(), isNull);
      expect(store.clears, 1);
      expect(store.values['other'], 'private');
      expect(store.values['owner'], isNot('second'));
      garage.dispose();
      account.dispose();
    },
  );

  test(
    'unavailable storage reports cleanup failure and retries before reading',
    () async {
      final account = await signedInGarageAccount();
      final store = GarageMemorySelection();
      store.values['owner'] = 'second';
      final garage = GarageController(account, twoVehicles(), store);
      await garage.load();
      store.rejectClear = store.reject = true;
      final warning = Completer<void>();
      account.addListener(() {
        if (!warning.isCompleted &&
            (account.error ?? '').contains('temizlenemedi')) {
          warning.complete();
        }
      });
      await account.logout(expired: true);
      await warning.future;
      expect(account.error, contains('30 gün'));
      expect(account.accountId, isNull);
      expect(garage.selectedId, isNull);
      expect(store.clears, 1);
      await account.submit('login', {});
      final next = GarageController(account, twoVehicles(), store);
      await next.load();
      expect(next.selectedId, isNull);
      expect(next.loadError, isNotNull);
      store.rejectClear = store.reject = false;
      await next.load();
      expect(next.selectedId, 'first');
      expect(store.values['owner'], 'first');
      await garage.select('second');
      expect(store.values['owner'], 'first');
      next.dispose();
      garage.dispose();
      account.dispose();
    },
  );
  test(
    'selection write failure does not undo creation or change selection',
    () async {
      final account = await signedInGarageAccount();
      final api = GarageFakeApi()..vehicles.add({'id': 'old'});
      final store = GarageMemorySelection();
      final garage = GarageController(account, api, store);
      await garage.load();
      store.reject = true;
      expect(await garage.create({'brand': 'Toyota'}), isTrue);
      expect(garage.error, isNull);
      expect(garage.vehicles, hasLength(2));
      expect(garage.selectedId, 'old');
      expect(garage.failedSelection, 'vehicle-1');
      store.reject = false;
      await garage.select(garage.failedSelection!);
      expect(garage.failedSelection, isNull);
      expect(garage.selectedId, 'vehicle-1');
      expect(api.creates, 1);
      store.reject = true;
      await garage.select('old');
      expect(garage.selectedId, 'vehicle-1');
      expect(store.values['owner'], 'vehicle-1');
      expect(garage.failedSelection, 'old');
      garage.dispose();
      account.dispose();
    },
  );
  for (final failure in ['network', 'rate_limit']) {
    test('refresh $failure preserves session without stale retry', () async {
      final api = GarageFakeAccountApi()..refreshFailure = failure;
      final account = AccountController(api, GarageMemorySession());
      addTearDown(account.dispose);
      await account.submit('login', {});
      final sent = <String>[];
      Future<String> send(String token) async {
        sent.add(token);
        if (token == 'owner-0') throw const AccountFailure('session_invalid');
        return token;
      }

      await expectLater(
        account.authorized(send),
        throwsA(isA<AccountFailure>().having((e) => e.code, 'code', failure)),
      );
      expect(sent, ['owner-0']);
      expect(account.accountId, 'owner');
      api.refreshFailure = null;
      expect(await account.authorized(send), 'owner-2');
    });
  }
  for (final delayed in [1, 2]) {
    test('late 401 on attempt $delayed cannot affect next login', () async {
      final api = GarageFakeAccountApi();
      final account = AccountController(api, GarageMemorySession());
      addTearDown(account.dispose);
      await account.submit('login', {});
      final started = Completer<void>();
      final release = Completer<void>();
      final sent = <String>[];
      final pending = account.authorized<void>((token) async {
        sent.add(token);
        if (sent.length == delayed) {
          started.complete();
          await release.future;
        }
        throw const AccountFailure('session_invalid');
      });
      await started.future;
      await account.logout();
      api.owner = 'other';
      await account.submit('login', {});
      release.complete();
      await expectLater(pending, throwsA(isA<AccountFailure>()));
      expect(sent, [for (var i = 0; i < delayed; i++) 'owner-$i']);
      expect(api.refreshes, delayed - 1);
      expect(account.accountId, 'other');
    });
  }
  test(
    'GarageController keeps retry input, selection and owner boundary',
    () async {
      final account = await signedInGarageAccount();
      final api = GarageFakeApi();
      final selection = GarageMemorySelection();
      final garage = GarageController(account, api, selection);
      await garage.load();
      expect(garage.vehicles, isEmpty);
      final input = <String, Object?>{
        'requestId': 'request-1',
        'brand': 'Toyota',
        'model': 'Corolla',
        'modelYear': 2020,
        'fuelType': 'Benzin',
        'priceCents': 85000050,
      };
      api.failure = 'network';
      expect(await garage.create(input), isFalse);
      expect(garage.error, contains('korundu'));
      api.failure = null;
      expect(await garage.create(input), isTrue);
      expect(garage.selectedId, 'vehicle-2');
      await garage.select('foreign-vehicle');
      expect(garage.selectedId, 'vehicle-2');
      final reopened = GarageController(account, api, selection);
      await reopened.load();
      expect(reopened.selectedId, 'vehicle-2');
      await account.logout();
      await Future<void>.delayed(Duration.zero);
      expect(garage.vehicles, isEmpty);
      expect(selection.values, isEmpty);
      reopened.dispose();
      garage.dispose();
      account.dispose();
    },
  );

  test('two devices refresh without changing each other selection', () async {
    final firstAccount = await signedInGarageAccount();
    final secondAccount = await signedInGarageAccount();
    final api = GarageFakeApi()
      ..vehicles.addAll([
        {
          'id': 'one',
          'brand': 'Toyota',
          'model': 'Corolla',
          'modelYear': 2020,
          'fuelType': 'Benzin',
          'priceCents': 100,
        },
        {
          'id': 'two',
          'brand': 'Honda',
          'model': 'Civic',
          'modelYear': 2021,
          'fuelType': 'Benzin',
          'priceCents': 200,
        },
      ]);
    final firstStore = GarageMemorySelection();
    final secondStore = GarageMemorySelection();
    final first = GarageController(firstAccount, api, firstStore);
    final second = GarageController(secondAccount, api, secondStore);
    await Future.wait([first.load(), second.load()]);
    expect(first.selectedId, 'one');
    expect(second.selectedId, 'one');
    await first.select('two');
    await second.load();
    expect(first.selectedId, 'two');
    expect(second.selectedId, 'one');
    expect(firstStore.values['owner'], 'two');
    expect(secondStore.values['owner'], 'one');
    first.dispose();
    second.dispose();
    firstAccount.dispose();
    secondAccount.dispose();
  });

  test('second save tap cannot send another request', () async {
    final account = await signedInGarageAccount();
    final api = GarageFakeApi();
    final garage = GarageController(account, api, GarageMemorySelection());
    await garage.load();
    api.wait = Completer<void>();
    final input = <String, Object?>{
      'requestId': 'same-attempt',
      'brand': 'Toyota',
      'model': 'Corolla',
      'modelYear': 2020,
      'fuelType': 'Benzin',
      'priceCents': 100,
    };
    final first = garage.create(input);
    expect(garage.saving, isTrue);
    expect(await garage.create(input), isFalse);
    expect(api.creates, 1);
    api.wait!.complete();
    expect(await first, isTrue);
    expect(api.creates, 1);
    garage.dispose();
    account.dispose();
  });
}
