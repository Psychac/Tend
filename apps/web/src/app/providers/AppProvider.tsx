import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react';
import { reconcileSchedules, sweepOrphanFiles, type Deps } from '@tend/application';
import { deviceTimeZone } from '../../shared/hooks';
import { recordError } from '../../shared/utilities/diagnostics';
import { browserNotifier, type Notifier } from '../../infrastructure/notifications/notifier';
import { REMINDER_CHECK_MS, runReminders } from '../../infrastructure/notifications/reminderEngine';
import {
  exclusiveAcrossTabs,
  openChangeChannel,
  type ChangeChannel,
} from '../../shared/utilities/crossTab';
import {
  browserStorage,
  guardDatabase,
  guardFiles,
  type StorageControl,
} from '../../shared/utilities/storage';
import type { AttachmentStorage, Repositories, SyncStatusSource } from '@tend/contracts';
import {
  instantFromDate,
  localDateOf,
  type Clock,
  type Id,
  type IdGenerator,
  type UserId,
} from '@tend/domain';
import {
  createSqlRepositories,
  createSqlUnitOfWork,
  localOnlySyncStatus,
  migrateLocalDatabase,
  type SqlDatabase,
} from '@tend/infrastructure';
import { openAttachmentStorage } from '../../infrastructure/attachments';
import { openLocalDatabase } from '../../infrastructure/powersync';

/**
 * Phase 1 has no accounts (spec 3.5), so every record belongs to one fixed
 * local owner. Sync will reassign records to the signed-in user.
 */
export const LOCAL_OWNER_ID = '00000000-0000-4000-8000-000000000001' as UserId;

export interface AppServices {
  readonly deps: Deps;
  readonly repos: Repositories;
  /** The raw database, for whole-database operations such as backup and restore. */
  readonly db: SqlDatabase;
  /** How browser notifications are shown; replaceable in tests. */
  readonly notifier: Notifier;
  /** Persistence and usage of on-device storage; replaceable in tests. */
  readonly storage: StorageControl;
  /** Whether data is saved and synced; Phase 1 always reports local-only. */
  readonly syncStatus: SyncStatusSource;
}

const browserFiles: AttachmentStorage = openAttachmentStorage();

const systemClock: Clock = { now: () => instantFromDate(new Date()) };

const uuidGenerator: IdGenerator = {
  next<K extends string>(): Id<K> {
    return crypto.randomUUID() as Id<K>;
  },
};

export function createServices(
  db: SqlDatabase,
  notifier: Notifier = browserNotifier,
  storage: StorageControl = browserStorage,
  syncStatus: SyncStatusSource = localOnlySyncStatus,
  files: AttachmentStorage = browserFiles,
): AppServices {
  return {
    deps: {
      ownerId: LOCAL_OWNER_ID,
      clock: systemClock,
      ids: uuidGenerator,
      uow: createSqlUnitOfWork(db),
      files,
    },
    repos: createSqlRepositories(db),
    db,
    notifier,
    storage,
    syncStatus,
  };
}

type State =
  | { readonly status: 'loading' }
  | { readonly status: 'ready'; readonly services: AppServices }
  | { readonly status: 'error'; readonly message: string };

const AppContext = createContext<AppServices | null>(null);

interface Changes {
  /** Increases whenever data changes; screens re-query when it does. */
  readonly revision: number;
  readonly notifyChanged: () => void;
}

const ChangesContext = createContext<Changes | null>(null);

export function useApp(): AppServices {
  const services = useContext(AppContext);
  if (!services) throw new Error('useApp must be used inside <AppProvider>');
  return services;
}

/** The services if the app is open, or null: for error screens that may render before it is. */
export function useOptionalApp(): AppServices | null {
  return useContext(AppContext);
}

export function useChanges(): Changes {
  const changes = useContext(ChangesContext);
  if (!changes) throw new Error('useChanges must be used inside <AppProvider>');
  return changes;
}

let sharedDatabase: Promise<SqlDatabase> | undefined;

/**
 * One database per file: React StrictMode mounts effects twice in development,
 * and PowerSync must not be opened twice for the same file. A failed open is
 * not cached, so a reload-free retry is possible.
 */
const openSharedDatabase = (): Promise<SqlDatabase> => {
  sharedDatabase ??= openLocalDatabase({
    // Two tabs starting together must not both migrate.
    migrate: (db) => exclusiveAcrossTabs(() => migrateLocalDatabase(db)),
  }).catch((e: unknown) => {
    sharedDatabase = undefined;
    throw e;
  });
  return sharedDatabase;
};

interface Props {
  readonly children: ReactNode;
  /** Replaceable in tests. */
  readonly open?: () => Promise<SqlDatabase>;
  readonly notifier?: Notifier;
  readonly storage?: StorageControl;
  readonly syncStatus?: SyncStatusSource;
  /** Where attachment files are kept; replaceable in tests. */
  readonly files?: AttachmentStorage;
  /** How often to check whether the date has changed; replaceable in tests. */
  readonly dayCheckMs?: number;
}

/**
 * Opens the on-device database, then keeps schedules reconciled: once at
 * startup and whenever the app becomes visible again (spec 11). If storage
 * cannot be opened the user is told, rather than shown a broken app (spec 9.3).
 */
export function AppProvider({
  children,
  open = openSharedDatabase,
  notifier = browserNotifier,
  storage = browserStorage,
  syncStatus = localOnlySyncStatus,
  files = browserFiles,
  dayCheckMs = REMINDER_CHECK_MS,
}: Props) {
  const [state, setState] = useState<State>({ status: 'loading' });
  const [storageFull, setStorageFull] = useState(false);
  const [revision, setRevision] = useState(0);
  const channel = useRef<ChangeChannel | null>(null);
  // Re-reads in this tab and tells the others to do the same.
  const notifyChanged = useCallback(() => {
    setRevision((r) => r + 1);
    channel.current?.announce();
  }, []);
  const changes = useMemo(() => ({ revision, notifyChanged }), [revision, notifyChanged]);

  useEffect(() => {
    let cancelled = false;
    let onVisible: (() => void) | undefined;
    let timer: ReturnType<typeof setInterval> | undefined;
    let dayTimer: ReturnType<typeof setInterval> | undefined;

    // Another tab changed the shared database: re-read, without announcing again.
    channel.current = openChangeChannel(() => setRevision((r) => r + 1));
    let persistenceAsked = false;
    // Ask once, after the first thing worth keeping has been written (spec 9.3).
    const onFirstWrite = () => {
      if (persistenceAsked) return;
      persistenceAsked = true;
      void storage.requestPersistence();
    };
    open()
      .then((rawDb) => {
        if (cancelled) return;
        const db = guardDatabase(rawDb, {
          onWrite: onFirstWrite,
          onFull: () => setStorageFull(true),
        });
        const guardedFiles = guardFiles(files, {
          onWrite: onFirstWrite,
          onFull: () => setStorageFull(true),
        });
        const services = createServices(db, notifier, storage, syncStatus, guardedFiles);
        const remind = () =>
          exclusiveAcrossTabs(() => runReminders(services, notifier)).catch((e: unknown) => {
            recordError('reminders', e);
            console.error('Reminder check failed', e);
          });
        const reconcile = () => {
          // A failed reconcile must never stop the app from working.
          exclusiveAcrossTabs(async () => {
            await reconcileSchedules(services.deps);
            // Files left by an interrupted attach; recent ones are spared (see sweepOrphanFiles).
            await sweepOrphanFiles(services.repos, services.deps.files, Date.now());
          })
            .then(() => {
              if (!cancelled) notifyChanged();
              // Reminders look at what is outstanding, so they run once it is up to date.
              return remind();
            })
            .catch((e: unknown) => {
              recordError('schedules', e);
              console.error('Schedule reconciliation failed', e);
            });
        };
        reconcile();
        onVisible = () => {
          if (document.visibilityState === 'visible') reconcile();
        };
        document.addEventListener('visibilitychange', onVisible);
        // While the app is open, keep checking. Opening or returning to the app also checks,
        // so nothing depends on this timer running (spec 11).
        timer = setInterval(() => void remind(), REMINDER_CHECK_MS);
        // Screens work out "today" when they re-read, and they only re-read on a change. An app
        // left open overnight would keep showing yesterday, so a new date triggers a refresh.
        const today = () => localDateOf(services.deps.clock.now(), deviceTimeZone());
        let day = today();
        dayTimer = setInterval(() => {
          const now = today();
          if (now === day) return;
          day = now;
          reconcile();
        }, dayCheckMs);
        setState({ status: 'ready', services });
      })
      .catch((e: unknown) => {
        if (cancelled) return;
        recordError('storage', e);
        console.error('Could not open local storage', e);
        setState({ status: 'error', message: e instanceof Error ? e.message : String(e) });
      });

    return () => {
      cancelled = true;
      channel.current?.close();
      channel.current = null;
      if (onVisible) document.removeEventListener('visibilitychange', onVisible);
      if (timer) clearInterval(timer);
      if (dayTimer) clearInterval(dayTimer);
    };
  }, [open, notifier, storage, syncStatus, files, notifyChanged, dayCheckMs]);

  if (state.status === 'loading') {
    return <p className="p-4 text-muted">Opening your data…</p>;
  }
  if (state.status === 'error') {
    return (
      <div
        role="alert"
        className="m-4 rounded border border-danger-line bg-danger-soft p-4 text-danger"
      >
        <h2 className="font-semibold">Your data could not be opened</h2>
        <p className="mt-1 text-sm">
          Tend stores everything on this device, and this browser would not open its storage.
          Private browsing, a full disk, or a browser without the required storage support can cause
          this. Nothing has been lost; try a regular window or another browser.
        </p>
        <p className="mt-2 text-xs text-danger">Details: {state.message}</p>
      </div>
    );
  }
  return (
    <AppContext.Provider value={state.services}>
      <ChangesContext.Provider value={changes}>
        {storageFull ? (
          <div
            role="alert"
            className="m-4 rounded border border-danger-line bg-danger-soft p-3 text-sm text-danger"
          >
            <p className="font-medium">Your last change was not saved.</p>
            <p className="mt-1">
              This device has no room left for Tend&rsquo;s data. Everything already saved is
              intact. Free up space on this device, download a backup in Settings, then try again.
            </p>
            <button type="button" className="btn mt-2" onClick={() => setStorageFull(false)}>
              Dismiss
            </button>
          </div>
        ) : null}
        {children}
      </ChangesContext.Provider>
    </AppContext.Provider>
  );
}
