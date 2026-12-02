# Student App UX Specification

## 1. Design direction

- Modern, calm, exam-focused UI; avoid gamified clutter.
- Material 3 with a restrained color system.
- Light and dark themes.
- Hindi readability: use a high-quality Devanagari font such as Noto Sans Devanagari; verify bundled licensing and rendering.
- English font can use Inter or platform fallback.
- Minimum comfortable touch targets and strong contrast.
- Responsive layouts for small Android devices.
- Support dynamic text scaling.

## 2. Main navigation

Bottom navigation:
- Home
- Practice
- Notes
- Performance
- Profile

## 3. Screens and states

### Onboarding
- Welcome and value proposition.
- Sign in/register.
- Email OTP / phone OTP depending on configured provider.
- Google sign-in optional.
- Profile setup with minimum required fields.
- Consent and privacy links.

### Home
- Selected target stream(s).
- Continue preparation card.
- Start mock test.
- Quick practice.
- Recent result.
- Recommended notes/topics based on actual weak areas.
- No fabricated streaks or progress.

### Stream selection
- Searchable list of published streams.
- Show recruitment/post name, notification reference and pattern verification status.
- Allow multiple streams.
- Explain if a stream is draft/unavailable.

### Practice
- Select section/topic/number of questions.
- Filter by content type and year.
- Immediate explanation only when permitted.
- Report question action.

### CBT exam
- Top bar: countdown, attempt status and connectivity/save indicator.
- Question number and section.
- Language toggle if translations exist.
- Answer options.
- Previous, clear, mark for review, save & next.
- Palette with visited/answered/review states.
- Submit confirmation with answered/unanswered counts.
- Auto-submit on server expiry.
- Keep screen awake only where supported and user consent/platform policy allows.
- No correct answer/explanation before result release.

### Result
- Score, correct/wrong/unanswered.
- Negative marks lost.
- Section/topic breakdown.
- Review answers after permitted release.
- Compare only against own history unless cohort statistics are valid.

### Notes
- Topic tree, search, Markdown renderer.
- Bookmark.
- Download/cache for offline use.
- Show content version and last verified date.
- Offline notes show last sync timestamp.

### Performance
- Last 10 mock trend (if at least one exists).
- Accuracy, speed and negative-mark loss.
- Topic heatmap.
- Separate practice and mock analytics.
- Empty state explains how to generate data.

### Profile
- Selected streams.
- Account settings.
- Session/device management.
- Privacy, export and delete account.

## 4. UX acceptance

- All network operations show loading, error and retry states.
- Exam answer save state is obvious.
- No silent loss of response.
- Back navigation during active exam is guarded.
- App restart restores active attempt from server.
- Hindi text does not clip in options, palette or charts.
- Screen-reader labels exist for controls and palette states.
