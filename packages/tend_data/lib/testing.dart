/// Test doubles for `tend_data`: the in-memory server for the sync engine's
/// tests, the simulation harness (tech spec TX62) and the app in Chrome.
library;

export 'src/fake_sync_server.dart';
// The raw local-state writers, for tests that set up a database by hand
// (QS90). The app goes through the store.
export 'src/local_state.dart'
    show appendPurgeRecord, deleteLocalState, writeLocalState;
