# Habit Tracking Applications: Competitor Teardown & Domain Architecture Research

**Document type:** Product & Engineering Research  
**Version:** 1.0  
**Date:** 18 November 2026  
**Status:** Research completed; domain specification pending

---

## 1. Executive Summary

This document examines six habit and productivity applications to identify their underlying domain concepts, tracking mechanisms, scheduling models, evaluation systems and engagement strategies.

The applications studied are:

1. HabitNow
2. Lunatask
3. Habitify
4. Loop Habit Tracker
5. Habitica
6. TickTick

Each application approaches personal productivity differently.

| Application | Primary strength                                                    |
| ----------- | ------------------------------------------------------------------- |
| HabitNow    | Comprehensive habit and routine management                          |
| Lunatask    | Habit scheduling and distinction between habits and recurring tasks |
| Habitify    | Flexible measurement and progress logging                           |
| Loop        | Habit strength and long-term behavioural analytics                  |
| Habitica    | Gamification and progression systems                                |
| TickTick    | Integration of habits with broader productivity workflows           |

The objective is not to reproduce any particular application. It is to extract useful concepts and design an extensible domain architecture that can support habits, tasks, chores, routines, personal goals and other forms of personal activity tracking.

### Principal findings

- Habit definitions, schedules, goals and historical records should be independent.
- Completion should be represented through activity records rather than a single boolean.
- Measurement type and input method should be separate concepts.
- Daily and weekly goals require different evaluation semantics.
- Skipped activities must be distinguished from failed activities.
- Streaks and habit strength should be calculated independently.
- Calendar entries should represent planned time allocations, not proof of completion.
- Gamification should be an independent subsystem.
- Historical corrections must not silently destroy original activity history.
- Tasks, habits, chores and routines should retain their own domain identities while sharing infrastructure.

---

## 2. Competitor Analysis

### 2.1 HabitNow

**Product positioning:** Comprehensive habit, routine and task management.

HabitNow combines several productivity concepts in one application:

- Habits
- Tasks
- Routines
- Reminders
- Timers
- Categories
- Statistics

Its important design characteristic is supporting different kinds of tracking without requiring users to manage separate applications.

#### Tracking model

Different types of goals require different measurement mechanisms.

| Example                  | Measurement                     |
| ------------------------ | ------------------------------- |
| Meditate                 | Boolean                         |
| Drink water              | Quantity                        |
| Read                     | Duration                        |
| Exercise                 | Count                           |
| Complete morning routine | Checklist or grouped activities |

A numeric habit should support cumulative progress.

For example:

A water consumption habit with a target of eight glasses should support multiple entries throughout the day.

The system should aggregate those entries rather than overwrite the previous value.

#### Scheduling

The conceptual scheduling requirements include:

- Daily recurrence
- Selected weekdays
- Specific dates
- Periodic targets
- Multiple completions
- Start and end dates

A three-times-per-week gym habit should not necessarily require fixed weekdays.

#### Architectural takeaway

HabitNow is a useful reference for a unified daily productivity experience with multiple measurement modes.

Its implementation schema is not publicly established by this research; the conceptual model here is reconstructed from product capabilities.

Official reference: https://habitnow.app/

---

### 2.2 Lunatask

**Product positioning:** Integrated personal productivity, habit tracking, journaling and task management.

Lunatask has one of the most interesting conceptual models among the applications studied.

#### Habit dimensions

Its documentation distinguishes:

| Dimension          | Options           |
| ------------------ | ----------------- |
| Tracking period    | Daily / Weekly    |
| Tracking frequency | Once / Many times |
| Behaviour          | Regular / Bad     |

Examples:

- Daily, once: meditate once a day.
- Daily, many times: take medication multiple times a day.
- Weekly, once: complete an activity once a week.
- Weekly, many times: exercise three times per week.
- Bad habit: track the number of cigarettes smoked.

Weekly habits are evaluated over the entire week, rather than requiring completion on predetermined weekdays.

Lunatask explicitly describes weekly habits as another view over daily activity tracking.

This suggests a valuable architectural principle:

**Activity events should be more fundamental than the period used to display or evaluate them.**

#### Habits versus recurring tasks

Both represent recurring activities, but their semantics differ.

| Property                  | Habit            | Recurring task             |
| ------------------------- | ---------------- | -------------------------- |
| Recurrence                | Yes              | Yes                        |
| Streak                    | Yes              | No                         |
| Flexible recurrence rules | Limited          | More extensive             |
| Calendar scheduling       | Can be automatic | Usually manually scheduled |
| Habit analytics           | Yes              | No                         |

A reading habit and a monthly expense-report obligation should not necessarily share the same business rules.

#### Calendar integration

Lunatask separates:

1. Habit definition.
2. Habit recurrence.
3. Calendar scheduling.
4. Actual activity completion.

A habit can exist without a calendar time block.

A calendar occurrence represents a plan. A completion entry represents what actually happened.

#### Architectural takeaway

Adopt the separation between habits and recurring tasks, along with independent scheduling, activity history and calendar projections.

Official reference: https://lunatask.app/docs/features/habits

---

### 2.3 Habitify

**Product positioning:** Advanced habit measurement and progress tracking.

Habitify is particularly useful for understanding how users record measurable progress.

#### Goal configuration

A habit has an independent goal and schedule.

Example:

Habit: Reading

- Schedule: Monday, Wednesday and Friday.
- Measurement: Minutes.
- Target: 30 minutes.

The goal determines what constitutes success. The schedule determines when the habit is expected.

#### Progress recording

Habitify supports two important logging operations.

**Add**

Adds an amount to existing progress.

Example:

- Existing progress: 2 km.
- New entry: 3 km.
- Result: 5 km.

**Set**

Replaces the current progress value.

Example:

- Existing progress: 2 km.
- New value: 3 km.
- Result: 3 km.

These should be distinct operations in our tracking engine.

#### Completion states

Habitify distinguishes:

| State     | Meaning                                 |
| --------- | --------------------------------------- |
| Completed | Goal achieved                           |
| Failed    | Planned activity was not accomplished   |
| Skipped   | Activity was intentionally not expected |

This distinction is essential for accurate streak and completion calculations.

#### Other capabilities

- Daily, weekly and monthly goals.
- Custom measurement units.
- Duration tracking.
- Timers.
- Historical logging.
- Calendar views.
- Health integrations.
- Habit progress statistics.

#### Architectural takeaway

Separate measurement definitions, logging operations, completion states and historical records.

Official references:

https://intercom.help/habitify-app/en/

https://intercom.help/habitify-app/en/articles/9387661-record-progress-on-a-good-habit

---

### 2.4 Loop Habit Tracker

**Product positioning:** Minimalist, offline-first habit tracking with long-term behavioural analytics.

Loop is particularly valuable because its source code is publicly available under GPL-3.0.

Repository:

https://github.com/iSoron/uhabits

#### Habit strength

Loop differentiates between a traditional streak and habit strength.

A traditional streak represents consecutive successful periods.

Habit strength represents accumulated consistency over time.

Its documented scoring approach uses exponential smoothing.

Every repetition improves the score. Missed opportunities reduce it, but several missed days do not erase all historical progress.

This avoids treating a person who has maintained a habit for months as equivalent to someone who has only started.

#### Scheduling

Loop supports:

- Daily habits.
- Multiple repetitions per week.
- Every-other-day schedules.
- Reminders.
- Historical statistics.

Its evaluation engine must understand expected opportunities rather than simply counting calendar days.

#### Data architecture

Loop offers:

- Offline operation.
- Local data storage.
- CSV export.
- SQLite export.
- External check-in integrations.

The repository also separates core and Android-specific modules.

#### Architectural takeaway

Adopt:

- Local-first persistence.
- Reproducible historical analytics.
- Flexible scheduling.
- Habit strength as an independent evaluation strategy.
- Separation between domain logic and platform-specific interfaces.

Important licensing consideration: GPL-3.0 applies to Loop's source code. Its implementation should not be copied into a proprietary application without evaluating the licensing obligations.

Official references:

https://github.com/iSoron/uhabits

https://github.com/iSoron/uhabits/discussions/689

---

### 2.5 Habitica

**Product positioning:** Gamified habit formation and personal productivity.

Habitica is fundamentally different from traditional habit trackers.

It introduces an RPG progression system in which user actions affect character progression, health, experience and currency.

#### Task types

Habitica has three principal task categories:

| Type  | Purpose                                   |
| ----- | ----------------------------------------- |
| Habit | Repeatable positive or negative behaviour |
| Daily | Scheduled recurring obligation            |
| To-do | One-time task                             |

It also exposes Rewards as a task type in its API.

#### Habits

Habits can have:

- Positive scoring.
- Negative scoring.
- Both positive and negative scoring.
- Neither direction enabled.

Examples:

| Behaviour | Positive action | Negative action        |
| --------- | --------------- | ---------------------- |
| Exercise  | Exercise        | Skip workout           |
| Studying  | Study           | Procrastinate          |
| Drinking  | Drink water     | Drink sugary beverages |

This is more flexible than classifying everything as a good or bad habit.

#### Dailies

Dailies represent scheduled obligations.

They support:

- Daily recurrence.
- Selected weekdays.
- Interval-based recurrence.
- Monthly and yearly recurrence.
- Start dates.
- Checklists.
- Difficulty levels.
- Streaks.

Checklist items can contribute to partial completion.

#### To-dos

To-dos represent one-time work.

They support:

- Due dates.
- Notes.
- Tags.
- Checklists.
- Difficulty.
- Completion tracking.

Missing a to-do deadline does not have the same consequences as missing a scheduled Daily.

#### Rewards

Habitica supports user-defined rewards with configurable gold costs.

Examples:

- Watch a movie.
- Buy a game.
- Take a day off.

Rewards create an exchange between accumulated effort and user-defined gratification.

#### RPG progression

The progression system includes:

- Experience.
- Gold.
- Health.
- Mana.
- Character levels.
- Strength.
- Intelligence.
- Constitution.
- Perception.
- Equipment.
- Skills.

The important architectural distinction is that completing an activity and calculating its progression rewards are separate operations.

Conceptually:

Activity event → Scoring engine → Progression result.

#### Social systems

Habitica also includes:

- Parties.
- Quests.
- Guilds.
- Challenges.
- Shared objectives.

These introduce group accountability and collaborative progression.

#### Scheduling and day boundaries

Dailies are evaluated using a configurable daily reset boundary.

A day boundary should therefore be considered a user-level scheduling policy, rather than assuming every tracking day ends at midnight.

#### Architectural takeaway

Adopt:

- Positive and negative behavioural interactions.
- Checklist-based partial completion.
- Custom rewards.
- An independent progression engine.
- Configurable daily boundaries.
- Optional social challenges in a future version.

Official references:

https://habitica.com/

https://habitica.com/apidoc/

https://github.com/HabitRPG/habitica

---

### 2.6 TickTick

**Product positioning:** Unified productivity management.

TickTick combines:

- Task management.
- Habit tracking.
- Calendar.
- Reminders.
- Pomodoro.
- Focus statistics.
- Lists and tags.
- Collaboration.

Its main lesson is that habits should integrate into the broader productivity experience without necessarily sharing task-completion semantics.

#### Habit recording methods

TickTick documents three methods.

| Method              | Behaviour                              | Example            |
| ------------------- | -------------------------------------- | ------------------ |
| Automatic recording | Each check-in adds a predefined amount | One glass of water |
| Manual recording    | User enters the actual amount          | Pages read         |
| Complete all        | One action completes the period        | Go to bed early    |

This highlights an important separation:

Measurement type and input method are different concepts.

A duration habit could use a timer or manual entry.

A quantity habit could use automatic increments or manual entry.

#### Historical corrections

TickTick allows users to add missed check-ins retrospectively through its monthly habit view.

It also supports archiving and restoring habits.

This means historical records should be editable without confusing the time an activity occurred with the time it was entered.

#### Calendar and reminders

Habit reminders can appear on the calendar timeline.

However, a reminder is not the same thing as a scheduled occurrence or a completion record.

The system should maintain these distinctions.

#### Pomodoro and focus sessions

TickTick provides focus timers and statistics.

This is useful beyond habit tracking.

The same focus-session engine could support:

- Studying DSA.
- Coding.
- Reading.
- Project work.
- Other focused activities.

#### Architectural takeaway

Adopt:

- Independent input methods.
- Retrospective activity logging.
- Focus-session infrastructure.
- Calendar projections.
- Habit integration into daily productivity views.
- Archive and restore lifecycle management.

Official references:

https://ticktick.com/

https://help.ticktick.com/articles/7055781805944733696

https://help.ticktick.com/articles/7055792921664028672

---

## 3. Cross-Application Comparison

| Capability                  | HabitNow        | Lunatask      | Habitify      | Loop               | Habitica                    | TickTick      |
| --------------------------- | --------------- | ------------- | ------------- | ------------------ | --------------------------- | ------------- |
| Multiple measurement modes  | Yes             | Limited       | Yes           | Yes                | Limited                     | Yes           |
| Weekly aggregate goals      | Yes             | Yes           | Yes           | Yes                | Supported through schedules | Yes           |
| Positive/negative behaviour | Limited         | Yes           | Yes           | Primarily positive | Yes                         | Limited       |
| Historical corrections      | To investigate  | Yes           | Yes           | Yes                | Yes                         | Yes           |
| Streak tracking             | Yes             | Yes           | Yes           | Yes                | Yes                         | Yes           |
| Habit strength              | Not established | No            | No            | Yes                | No                          | No            |
| Task integration            | Yes             | Excellent     | Limited       | Minimal            | Excellent                   | Excellent     |
| Calendar integration        | Yes             | Yes           | Yes           | Reminders          | Limited                     | Excellent     |
| Gamification                | Basic           | Basic         | Basic         | Basic              | Extensive                   | Basic         |
| Focus timers                | Yes             | Yes           | Yes           | No                 | No                          | Yes           |
| Offline-first               | Android-focused | Sync-oriented | Sync-oriented | Yes                | Server-backed               | Sync-oriented |

This table reflects documented product capabilities and is not a comparison of internal database implementations.

---

## 4. Consolidated Architectural Findings

The six applications collectively suggest that a successful tracking system should not revolve around a single universal completion flag.

Different activities have different semantics.

Examples:

- Reading 20 pages: quantity threshold.
- Meditating 15 minutes: duration threshold.
- Exercising three times a week: aggregate frequency threshold.
- Avoiding junk food: negative behavioural tracking.
- Taking medication twice daily: multiple required completions.

A flexible system must accommodate all of these.

### 4.1 Separate activity definitions from historical records

A habit definition should describe what the user wants to track.

A historical record should describe what actually happened.

Editing a habit should not destroy its historical activity.

### 4.2 Separate schedules from goals

A schedule answers:

When should this activity happen?

A goal answers:

What constitutes success?

Example:

- Schedule: Monday, Wednesday, Friday.
- Goal: 30 minutes.

Neither should be embedded inside the other.

### 4.3 Separate measurement from input method

Proposed measurement types:

- Boolean.
- Count.
- Duration.
- Quantity.

Proposed input methods:

- Increment.
- Manual entry.
- Complete all.
- Timer.

This allows multiple ways to record the same kind of activity.

### 4.4 Separate planning from actual activity

A calendar block represents planned time.

An activity entry represents actual work performed.

A reminder represents a notification instruction.

These are separate entities.

### 4.5 Separate streaks from habit strength

Streaks represent consecutive successful periods.

Habit strength represents accumulated consistency over time.

Neither should be used as a substitute for the other.

### 4.6 Make gamification optional

Experience, currency, achievements, rewards and challenges should consume activity events through a separate progression engine.

The tracking system must remain functional when gamification is disabled.

---

## 5. Proposed Domain Architecture

### 5.1 Core domain entities

| Entity       | Responsibility               |
| ------------ | ---------------------------- |
| Activity     | Common identity and metadata |
| Habit        | Behaviour definition         |
| Task         | Actionable obligation        |
| Chore        | Maintenance activity         |
| Routine      | Collection of activities     |
| PersonalGoal | Longer-term outcome          |
| Category     | Activity classification      |
| Tag          | Flexible organization        |

Habits, tasks, chores and routines should retain their own domain identities.

Shared infrastructure should not imply identical business rules.

### 5.2 Shared infrastructure

| Component           | Responsibility                       |
| ------------------- | ------------------------------------ |
| Scheduling Engine   | Recurrence and occurrence generation |
| Measurement Engine  | Tracking values and aggregation      |
| Activity History    | Actual activity records              |
| Checklist Engine    | Partial completion                   |
| Timer Engine        | Duration and focus sessions          |
| Reminder Engine     | Notifications                        |
| Calendar Projection | Planned time allocations             |
| Evaluation Engine   | Period success determination         |
| Analytics Engine    | Historical statistics                |

### 5.3 Engagement infrastructure

| Component          | Responsibility                         |
| ------------------ | -------------------------------------- |
| Scoring Engine     | Convert qualifying events into rewards |
| Progression Engine | Experience and levels                  |
| Reward Economy     | User-defined reward purchases          |
| Achievement Engine | Milestones                             |
| Challenge Engine   | Shared objectives                      |

### 5.4 Conceptual architecture

The system should have four major layers:

1. Core activity domains.
2. Shared scheduling and tracking infrastructure.
3. Evaluation and analytics.
4. Optional engagement and gamification.

This prevents the habit module from becoming responsible for every feature in the application.

---

## 6. Proposed Entity Inventory

| Module          | Proposed entities                           |
| --------------- | ------------------------------------------- |
| Core            | Activity, Category, Tag                     |
| Habits          | Habit, BehaviourPolicy                      |
| Scheduling      | Schedule, ScheduleVersion, Occurrence       |
| Measurement     | MeasurementDefinition, Goal, HabitEntry     |
| Tasks           | Task, Subtask, Dependency                   |
| Routines        | Routine, RoutineItem                        |
| Chores          | Chore, MaintenanceRecord                    |
| Time            | TimerSession, FocusSession                  |
| Notifications   | Reminder, Notification                      |
| Analytics       | HabitPeriod, MetricSnapshot                 |
| Gamification    | UserProgress, Currency, Reward, Achievement |
| Social (future) | Challenge, Group, SharedGoal                |

These are proposed conceptual entities, not a final database schema.

---

## 7. Important Business Rules

The following rules should guide future implementation.

1. Habit definitions and historical entries must be independent.
2. Schedules must support effective dates and versioning.
3. Goals and schedules must be independently configurable.
4. Activity entries must record actual events, not merely target achievement.
5. Period evaluation must determine whether a goal was satisfied.
6. Completed, partial, failed and skipped outcomes must remain distinct.
7. Calendar blocks must not be treated as completion records.
8. Historical metrics must be reproducible from source records.
9. Habit modifications must not silently rewrite historical results.
10. Multiple entries per period must be supported.
11. Historical activity corrections must be supported.
12. Reminders must not automatically imply failure when ignored.
13. Archived activities must retain historical data.
14. Timezone and day-boundary policies must be configurable.
15. Gamification must not be required for tracking functionality.

---

## 8. Outstanding Product Decisions

Before finalizing the architecture, the following questions need explicit answers.

| Question                                              | Architectural implication         |
| ----------------------------------------------------- | --------------------------------- |
| Can one habit have multiple independent targets?      | Multiple goal definitions         |
| Can targets vary by weekday?                          | Schedule-aware goal configuration |
| How should partial weekly completion affect streaks?  | Period evaluation policy          |
| Can routine items depend on previous items?           | Routine dependency model          |
| How do schedule changes affect historical statistics? | Schedule versioning               |
| Should negative habits use limits or counters?        | Behaviour-specific evaluation     |
| Can rewards be linked to achievements?                | Progression event rules           |
| Can habits have multiple measurement units?           | Flexible measurement model        |
| Can users record multiple sessions per day?           | Event-based activity history      |
| Should tasks and habits share checklists?             | Reusable checklist infrastructure |

These decisions should be made during domain specification, not improvised during implementation.

---

## 9. Recommended Feature Adoption

| Application | Features to adopt                                                  |
| ----------- | ------------------------------------------------------------------ |
| HabitNow    | Multiple tracking modes, daily dashboard, routines                 |
| Lunatask    | Habit/task distinction, weekly evaluation, calendar independence   |
| Habitify    | Add/set operations, retrospective logging, measurement flexibility |
| Loop        | Habit strength, long-term analytics, local-first architecture      |
| Habitica    | Behaviour scoring, progression, rewards, achievements              |
| TickTick    | Input methods, focus sessions, calendar projection                 |

The objective is to combine their strongest ideas into a coherent system rather than replicate their individual implementations.

---

## 10. Recommended Implementation Direction

The next phase should be domain modelling and business-rule specification.

Recommended order:

1. Define Habit, Task, Chore, Routine and PersonalGoal.
2. Define scheduling and recurrence semantics.
3. Define measurement, logging and completion semantics.
4. Define period evaluation, streaks and habit strength.
5. Define historical corrections and lifecycle management.
6. Define timers, reminders and calendar integration.
7. Define optional progression and reward systems.
8. Derive database schemas and application architecture.

### Architectural preference

Use independently modelled domain entities with shared infrastructure.

A habit is a behaviour to cultivate.

A task is an obligation to complete.

A chore is a maintenance activity.

A routine is an organized collection of activities.

A personal goal is a longer-term desired outcome.

They may share scheduling, reminders, history, timers and analytics, but they should not be forced into identical lifecycle and completion rules.

---

## 11. Research References

Primary product documentation and source repositories:

**HabitNow**

- https://habitnow.app/
- https://play.google.com/store/apps/details?id=com.habitnow

**Lunatask**

- https://lunatask.app/
- https://lunatask.app/docs/features/habits

**Habitify**

- https://intercom.help/habitify-app/en/
- https://intercom.help/habitify-app/en/articles/9387661-record-progress-on-a-good-habit

**Loop Habit Tracker**

- https://github.com/iSoron/uhabits
- https://github.com/iSoron/uhabits/discussions/689

**Habitica**

- https://habitica.com/
- https://habitica.com/apidoc/
- https://github.com/HabitRPG/habitica

**TickTick**

- https://ticktick.com/
- https://help.ticktick.com/articles/7055781805944733696
- https://help.ticktick.com/articles/7055792921664028672

---

## Conclusion

The research demonstrates that building a comprehensive habit tracker is not primarily a matter of creating a calendar with checkboxes.

It requires a flexible system for defining behaviours, scheduling expectations, measuring progress, evaluating outcomes, maintaining historical records and optionally encouraging consistency through rewards and progression.

The strongest architectural direction is a modular, local-first personal activity management system with independently modelled domains and shared infrastructure.

The competitor research provides the foundation. The next deliverable should be a detailed domain specification with concrete examples, state transitions, scheduling rules, evaluation algorithms and edge-case handling.
