import 'cove_storage_backend_stub.dart'
    if (dart.library.io) 'cove_storage_backend_io.dart'
    as platform;

/// Selects CovePlayer's platform storage before any persisted state is read.
void installCoveStorageBackend() => platform.installCoveStorageBackend();
