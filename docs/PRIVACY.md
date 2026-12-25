# Privacy

This page says, in plain words, what the app does with your information. It is written so it can also serve as
the app's privacy policy page.

**The short version.** The app collects nothing. Your texts, your settings and your place in each text stay on
your phone or tablet. There are no accounts, no ads, no analytics and no tracking. The app uses the internet in
two places only, and only when you tap a button that says so: fetching text from a link, and downloading the
optional natural voice.

## What stays on your device

- **Your texts.** Pasted text, imported files (.txt, .md, .epub, .pdf) and fetched articles are saved inside the
  app's private storage on your device. The app never uploads them.
- **Your place and your settings.** Where you stopped reading, your page colour, font, spacing, reading guide and
  speech choices are saved on your device.
- **Pictures you share.** If you share a picture of text with "Send to reader", the words are read on your device
  by iOS text recognition. The picture is not saved and is not sent anywhere.
- **Scanning a page.** If you choose "Scan a page", the app asks iOS for the camera, or you pick a photo in Apple's
  own photo window, which shows the app only what you pick. The words are read on your device. The picture is not
  kept and is not sent anywhere. Without your tap the camera is never used.
- **Listening.** Text is spoken by the voices installed on your device. The app does not use an online voice
  service. If you want a better voice, you can download one in iOS Settings, or the optional natural voice below.
- **Natural voice (optional).** If you tap "Download voice" in Settings, the app downloads the voice files (about
  400 MB) from Hugging Face. As with any download, that site sees your internet address at that time. Your text is
  never sent: the voice then runs on your device. You can remove it again in Settings.
- **Your own voice (Personal Voice).** If you turn this on, the app asks iOS for permission to speak with a voice
  you made in iOS Settings. That voice is made and kept on your device by iOS. The app can speak with it, but it
  cannot copy it, and nothing is uploaded. The app does not clone voices.
- **Timers.** The tired-eyes reminder, the sleep timer and the study timer are plain timers on your device. If you
  want to be told about a break while the app is closed, the app asks iOS to show a notification. It is made on your
  device; there is no push server. The background sounds are made on your device too.
- **Free picture books.** They are inside the app. Opening one uses no internet.
- **How fast you read.** To say "about 6 minutes left", the app remembers your usual reading speed on your device.
  You can clear it by removing the app. What you pick on the Try page stays on your device as well.
- **Backups.** Like most apps, the app's saved texts can be part of your device backup (iCloud or a computer) if
  you use backups. That is your device's own setting and it is under your control. The app has no sync of its own.

## Fetching text from a link

The app can get the text of a web page or of a public post on X from its link. It does this **only when you tap**
"Fetch from link (online)" on the Paste screen, or "Fetch text (online)" on a link waiting in your library. It never
does this on its own: not when the app opens, not when it comes back from the background, not while it is closed.

What happens when you tap:

- The app asks for that one address over a secure (https) connection, once. Nothing else is sent: no account, no
  cookies, no device name, no list of your texts. Tracking parts of the link (such as `utm_source`) are removed
  first.
- The request carries a common, generic browser name, the same for everyone, so it says nothing about you, your
  device or the app. iOS also adds the usual plain headers any web browser sends (for example your language).
- The site you asked for can see that an ordinary visit came from your internet address at that time, as with any
  web page you open. That is between you and that site. We never see it.
- For a post on X, the app asks X's public embed service (publish.twitter.com, which may pass you on to
  publish.x.com) for the text of that one post. The post's page is not opened. X can see which post was asked for.
- The app follows a redirect only to another secure public site, at most five times. It stops after 15 seconds, and
  it refuses anything bigger than 5 MB. Pictures, video and downloads are not fetched. Links that point straight
  at a device on your own network (a number address such as a router's, or a name like printer.local) are
  refused.
- The request does not use cookies, a cache or saved logins, and it does not run in the background.
- The text it brings back is saved on your device like any pasted text. The link then leaves your "Links waiting"
  list.

**Facebook and Instagram.** The app does not contact Facebook or Instagram at all. They do not let apps read posts.
The app says so and suggests you copy the text, or share a screenshot, instead.

**Links waiting.** When you share a link to the app with "Send to reader", it waits in a small list on your device
("Links waiting"). Nothing is fetched until you tap "Fetch text (online)". You can remove a link at any time.

We run no server. The request goes straight from your device to the site you chose. It does not pass through us,
and we never receive the link, the page or the text.

## Share extension and the shared folder

"Send to reader" (the share sheet entry) hands text, text read from a picture, or a link to the app. To do that, the
share entry and the app use one shared folder on your device (an App Group, `group.com.lagomreader.app`). Only this
app and its share entry can read it. When the app opens, it moves what is in that folder into your library and
removes the shared copy. The share entry itself uses no internet connection.

## What the App Store label says

On the App Store the app's privacy answer is **Data Not Collected**. That is accurate: nothing leaves the app
for us or for anyone we work with, we use no third-party code that collects anything, and the app does not track
you. The fetch described above is a request you start to a site you choose. We do not receive or keep any of it.

For reviewers, the privacy manifest in the app (`PrivacyInfo.xcprivacy`) says:

- No tracking, and no tracking domains.
- No collected data types.
- Three "required reason" system calls: reading and saving the app's own settings (`UserDefaults`, reason `CA92.1`)
  and the few values it shares with "Send to reader" (reason `1C8F.1`); reading the date of the app's own saved files
  (file timestamps, reason `C617.1`); and measuring the time between two taps (system boot time, reason `35F9.1`).
  Making a web request is not on that list. "Send to reader" has a manifest of its own.

## If this ever changes

If a future version adds anything that uses the internet in a new way, such as an online voice, this page and the
App Store privacy answer will be updated before that version is released, and it will be something you switch on
yourself.

If you have questions about privacy, please use the support link on the app's App Store page.
