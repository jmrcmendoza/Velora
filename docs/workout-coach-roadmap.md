# Velora Workout Coach Roadmap

## Product Principle

Velora's workout coach should answer one question before generating a routine:

> What does this user need today to keep progressing safely?

The coach should feel personal, steady, and specific. It should prioritize consistency, clean form, recovery, and gradual progression over intensity.

## Phase 1: Rich Daily Workout Plans

Status: planned for immediate implementation.

- Generate a structured workout for today from profile, goal, Health data, readiness, notes, available time, and coaching tone.
- Include a workout header with focus area, estimated duration, intensity target, and a short reason for today's plan.
- Render warm-up, exercise cards, cooldown, and post-workout reflection questions.
- Give every main exercise an easier option, harder option, and pain-safe option.
- Keep safety rules non-negotiable: stop or reduce for sharp pain, joint pain, dizziness, chest pain, unusual shortness of breath, form breakdown, or repeated failed reps.
- Use tone to change wording only; safety and progression logic stay the same.
- Do not save workout completion feedback yet.

## Phase 2: Workout Preferences

Status: implemented.

- Add profile/settings fields for workout location, available equipment, training experience, current fitness level, preferred session duration, preferred workout time, weekly frequency target, preferred focus areas, disliked exercises, preferred exercises, injuries, joint discomfort, mobility limitations, and recovery constraints.
- Use these preferences to avoid generic templates and make daily workouts feel more grounded.
- Keep medical restriction handling conservative and non-diagnostic.

## Phase 3: Post-Workout Intelligence

- Status: implemented.

- Add a quick completion check-in after generated workouts.
- Track completed, partial, or skipped status, skipped exercises, session duration, difficulty rating, fatigue rating, pain or discomfort, energy later in the day, and user comments.
- Summarize locally whether the next workout should likely progress, maintain, or reduce.
- Never punish missed workouts or double volume to compensate. Restart with a manageable session and rebuild momentum.
- Do not feed completion history into workout generation yet.

## Phase 4: Coach Memory and Progression

- Status: implemented.

- Use the last 3 to 7 logged Velora workouts when generating the next plan.
- Progress only when recent workouts were completed, fatigue was manageable, no pain was reported, and consistency is good.
- Maintain when fatigue is moderate, completion was partial, feedback is unclear, sleep was poor, or mild discomfort appeared.
- Reduce when pain appears, fatigue is too high, several workouts are skipped, or skipped exercises repeat around the same movement.
- Progress gradually: add 1 to 2 reps, add 5 seconds to holds, add sets only after consistency, and use harder variations only after stable form.
- Remember meaningful patterns such as shoulder discomfort during push-ups, morning workout preference, typical 30-minute availability, fatigue after leg days, moderate progression tolerance, chest/core preference, and dislike of HIIT.
- Keep coach memory derived on demand from workout logs; do not persist a separate memory table yet.

## Future Guardrails

- The coach should not say "push through pain", "no excuses", "go all out", or "ignore discomfort".
- Preferred language includes "stop before form breaks", "reduce the variation if needed", "pain is feedback, not failure", and "consistency matters more than intensity".
- Readiness scoring can stay internal. If used, explain the result naturally instead of showing a raw score.
