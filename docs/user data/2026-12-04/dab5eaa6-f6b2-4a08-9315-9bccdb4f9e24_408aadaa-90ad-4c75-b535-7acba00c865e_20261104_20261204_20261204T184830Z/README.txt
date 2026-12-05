Data export
  organization: 408aadaa-90ad-4c75-b535-7acba00c865e
  dates:        2026-11-04 to 2026-12-04 (inclusive)
  metrics:      activity, daily_scores, sleep, biometrics, workout_biometrics, spot_check, workout

Folders (one CSV per participant in each, named <user_id>.csv; a
participant with no data for a folder has no file there):

  activity/             one row per minute the device recorded: steps ..
                        workout_seconds for the minute that starts at
                        timestamp_ms. A minute with no record has no row; a
                        recorded minute with no activity has a row of zeros.
                        Distance and calories are the stored per-minute values,
                        not rounded, so a day's minutes add up to the day's
                        totals. Active calories for a day are workout_calories
                        + total_step_calories - workout_step_calories.
  biometrics/           all-day biometrics and workout biometrics in one table,
                        ordered by timestamp_ms. Nothing is resampled: each row is
                        one measurement time, and the two share a row only when
                        their timestamps and UTC offsets are equal.
                          heart_rate_bpm .. spo2_pct  the all-day biometric reading
                                                    taken at timestamp_ms
                        Readings are the stored values, not rounded, so a day's
                        median reproduces the adherence report's daily value.
                        A reading whose values are all 0 is left out: 0 is not
                        a heart rate, respiration rate or HRV measurement.
                          workout_*                 a reading recorded during the
                                                    workout named in workout_name
                                                    (started at workout_start_timestamp_ms)
  sleep_and_scores/     one row per processed sleep (the sleeps the adherence
                        report counts), with that day's daily scores appended
                        (daily_* columns). A day with scores but no sleep gets a
                        scores-only row; a nap repeats its day's scores.
                        sleep_efficiency_pct is the adherence report's: minutes
                        asleep / minutes from sleep onset to wake-up. The sleep
                        score's efficiency input is sleep_efficiency_score_input_pct.
  workouts/             one row per workout, meditation or spot check. Fields
                        specific to the category (distance, steps, meditation graph,
                        spot-check HRV analysis, ...) are in the details_json column.
                        A workout whose summary was never processed has its
                        name, date and start time, blank end, offset and
                        durations, and details_json {"summary_missing":true};
                        the adherence report counts it too.
  raw_imu_ppg/          accelerometer (accX..), gyroscope (gyroX..) and optical
                        (ppg_..) samples from the device, merged on ts(ns).
  raw_bbi_temperature/  beat-to-beat intervals (bbiVal, ms) and skin temperature
                        (temperature_degC), merged on ts(ns).
  no_data/              one row per day on which none of the requested metrics has
                        any data (the metrics checked are listed, semicolon
                        separated). A day with any data, a workout included, is not
                        listed.
  manifest.csv          every exported participant, rows written per folder, and
                        any errors.

Conventions:
  user_id            first column of every row: the participant's user ID.
  date               YYYYMMDD, the local date the data was recorded on.
  local_time         the time of timestamp_ms on that date, in the UTC offset
                     it was recorded at, so a participant who traveled or
                     crossed a daylight saving change keeps their own clock
                     time: an all-day reading in its own offset, a workout
                     reading in its workout's (tz_offset_mins in workouts/),
                     and activity in its day's offset (see timestamp_ms).
  timestamp_ms       Unix milliseconds (UTC). Activity is stored per local
                     minute without an offset, so its timestamp is that minute
                     converted at the day's offset: the one most of that day's
                     all-day readings were taken at, else that day's sleeps',
                     else its workouts', else the participant's offset at
                     their last sync. On a day the clock changed, the minutes
                     on the other side of the change are off by the
                     difference; date and local_time are as recorded.
  ts(ns)             Unix nanoseconds (UTC), raw files.
  blank cell         no value (the dashboard export writes "--").
  sleep stage lists  bracketed, comma separated, e.g. [AWAKE,LIGHT,DEEP].
