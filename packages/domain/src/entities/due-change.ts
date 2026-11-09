import { Issues } from '../core';
import type {
  ActivityId,
  DomainError,
  DueChangeId,
  Instant,
  LocalDate,
  Result,
  UserId,
} from '../core';
import { newMeta, type EntityMeta } from './meta';

export type DueChangeKind = 'skip' | 'cancel' | 'snooze' | 'move';

/**
 * A person's decision about one due date of an activity, kept as its own small record. What is
 * due is worked out from a schedule's rule plus these and the completions, so a device never
 * writes the dates themselves and two devices cannot create the same date twice. Append-only:
 * the latest change to a date wins.
 */
export interface DueChange {
  readonly id: DueChangeId;
  readonly meta: EntityMeta;
  readonly activityId: ActivityId;
  /** The date the rule produced; what the change refers to. */
  readonly dueOn: LocalDate;
  readonly kind: DueChangeKind;
  /** Snooze: the day it comes back. Move: the day it moves to. */
  readonly target?: LocalDate | undefined;
  /** The local day the person made the change; a skip or cancel restarts a completion interval from here. */
  readonly madeOn: LocalDate;
  readonly reason?: string | undefined;
}

export interface NewDueChange {
  readonly id: DueChangeId;
  readonly ownerId: UserId;
  readonly now: Instant;
  readonly activityId: ActivityId;
  readonly dueOn: LocalDate;
  readonly kind: DueChangeKind;
  readonly target?: LocalDate | undefined;
  readonly madeOn: LocalDate;
  readonly reason?: string | undefined;
}

export function createDueChange(input: NewDueChange): Result<DueChange, DomainError> {
  const issues = new Issues();
  const needsTarget = input.kind === 'snooze' || input.kind === 'move';
  issues.check(
    !needsTarget || input.target !== undefined,
    'target',
    'is required to snooze or move',
  );
  return issues.finish(() => ({
    id: input.id,
    meta: newMeta(input.ownerId, input.now),
    activityId: input.activityId,
    dueOn: input.dueOn,
    kind: input.kind,
    target: needsTarget ? input.target : undefined,
    madeOn: input.madeOn,
    reason: input.reason,
  }));
}
