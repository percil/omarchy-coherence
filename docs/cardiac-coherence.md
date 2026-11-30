# Cardiac coherence: notes behind the defaults

These are the notes used to choose the plugin's rhythm, ratio and session length. Each claim below comes from the abstract or text of the source it cites. Where a default rests on common practice rather than a study, these notes say so.

This plugin is a breathing pacer, not a medical device. Stop if slow breathing makes you dizzy or uncomfortable.

## What it is

Breathing slowly, at about 6 breaths per minute, makes heart rate rise on each inhale and fall on each exhale in large, regular waves. At this pace the breathing rhythm and the blood-pressure reflex (baroreflex) reinforce each other, so heart rate variability (HRV) becomes much larger than during normal breathing. In HRV biofeedback, the rate that gives the largest swing for a given person is called their **resonance frequency**. In French-speaking countries the practice is usually called *cohérence cardiaque*.

Normal breathing is much faster. Lehrer & Gevirtz (2014): "For most people, most of the time, breathing frequency is between 0.15 and 0.4 Hz, or 9 to 24 breaths per minute."

## Rhythm: how many breaths per minute

- **About 6 per minute is where the effect peaks for most people.** Lehrer & Gevirtz (2014): "most studies find that maximum effects usually are achieved when breathing at a rate of approximately 0.1 Hz (six breaths per minute)." They add: "we refined the average frequency for highest heart rate oscillations to be at about 0.09 Hz, or 5.5 breaths per minute."
- **The best rate differs from person to person.** Meehan & Shaffer (2024) put "the adult RF range between 4.5 and 6.5 bpm", citing Lehrer & Gevirtz.
- **5.5 per minute gave the highest HRV in one direct comparison.** Lin et al. (2014) tested 6 and 5.5 breaths per minute, each with a 5:5 and a 4:6 inhale:exhale ratio, in 47 students. "A breathing pattern of 5.5 bpm with an I:E ratio of 5:5 achieved greater HRV than the other breathing patterns", and all four patterns felt more relaxing than normal breathing.
- **A plain pacer is enough; you don't need an HRV sensor.** Laborde et al. (2022), 112 participants: 6 breaths per minute with HRV biofeedback and without it both lowered arousal, raised the feeling of control and raised RMSSD, a vagal HRV measure. The study found no difference between the two conditions over time.

**Plugin default: 6 breaths per minute, adjustable from 4.5 to 7 in half-breath steps.** 6 is the round figure most studies and coherence programmes use, and it gives a clean 10-second wave. Try **5.5** for the rate with the strongest single result. If you have an HRV sensor and want your own resonance frequency, measure it: try each rate from 6.5 down to 4.5 for a couple of minutes and keep the one with the biggest heart-rate swing.

## Ratio: inhale vs exhale

The evidence is mixed, and the differences are small:

- Meehan & Shaffer (2024) reviewed the earlier studies. Three found no ratio effect, one favoured equal halves (Lin et al.), four favoured a longer exhale and one a longer inhale. In their own original study (26 people) and its replication (16 people) at 6 breaths per minute, "IE ratio did not affect HRV time- and frequency-domain metrics" when comparing 1:2 with 1:1.
- Van Diest et al. (2014), 30 participants at 6 or 12 breaths per minute: a short inhale with a long exhale (ratio 0.42) brought "increased relaxation, stress reduction, mindfulness and positive energy" compared with a long inhale (2.33). It also gave more high-frequency HRV power, though only during slow breathing.

**Plugin default: equal halves (5 s in, 5 s out).** HRV does not seem to depend on the ratio, equal halves had the best HRV in Lin et al., and equal halves keep the guide a true sine wave: the rising half is the inhale and the falling half the exhale. The ratio is not configurable in 1.0. If a longer exhale feels better to you, the Van Diest result supports that choice.

## Session length and how often

- **5 minutes, several times a day, is a common-practice convention, not a finding from the studies above.** The widely used French "365" method (3 times a day, 6 breaths per minute, 5 minutes) is where these numbers come from. The studies here measured sessions of a few minutes each.
- The plugin defaults to a 5-minute session (1–30 minutes) and a reminder every 2 hours (15–480 minutes). Reminders are skipped while notifications are silenced, so a meeting or a focus block is never interrupted.
- Each session ends on a whole breath, the one closest to the length you asked for.

## Practical tips

- Breathe in through the nose, gently, without filling up completely. Slow is what matters, not deep. Over-breathing at this pace can make you light-headed.
- Let the belly move rather than the shoulders.
- Follow the ball rather than counting: up is in, down is out.

## Sources

- Lehrer, P. M., & Gevirtz, R. (2014). Heart rate variability biofeedback: how and why does it work? *Frontiers in Psychology*, 5, 756. <https://doi.org/10.3389/fpsyg.2014.00756>
- Lin, I. M., Tai, L. Y., & Fan, S. Y. (2014). Breathing at a rate of 5.5 breaths per minute with equal inhalation-to-exhalation ratio increases heart rate variability. *International Journal of Psychophysiology*, 91(3), 206–211. <https://pubmed.ncbi.nlm.nih.gov/24380741/>
- Van Diest, I., Verstappen, K., Aubert, A. E., Widjaja, D., Vansteenwegen, D., & Vlemincx, E. (2014). Inhalation/exhalation ratio modulates the effect of slow breathing on heart rate variability and relaxation. *Applied Psychophysiology and Biofeedback*, 39(3–4), 171–180. <https://doi.org/10.1007/s10484-014-9253-x>
- Laborde, S., et al. (2022). Psychophysiological effects of slow-paced breathing at six cycles per minute with or without heart rate variability biofeedback. *Psychophysiology*, 59, e13952. <https://doi.org/10.1111/psyp.13952>
- Meehan, Z. M., & Shaffer, F. (2024). Do longer exhalations increase HRV during slow-paced breathing? *Applied Psychophysiology and Biofeedback*, 49. <https://doi.org/10.1007/s10484-024-09637-2>
