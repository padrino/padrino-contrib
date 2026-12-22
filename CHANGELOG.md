# Changelog

## 0.3.0

Works with Padrino 0.18 and later on Ruby 2.7.8 and later, with or without ActiveSupport. With an
older Padrino, stay on 0.2.0.

### Upgrading from 0.2.0

* These modules are gone: `Helpers::AssetsCompressor`, `Helpers::JQuery`, `Helpers::Flash`,
  `FlashSession`, and the MongoMapper `permalink` and `search`. The README says what to do
  instead. Remove their `require` and `register` lines.
* Breadcrumb captions are escaped, so HTML in a caption shows as text. Pass the text alone.
* `exceptions_params_filter` hides every param and env key that *contains* one of its words,
  ignoring case, at any depth. The default list is now `passw`, `secret`, `token`, `_key`,
  `apikey` and `crypt`. A list of your own that names a short word may hide more than before; use
  a Regexp such as `/\Apin\z/i` to match a whole key.
* A path in `locale_exclusive_paths` excludes that path itself, not only the paths below it: with
  `['/admin']`, `/admin` is served without a locale, and `/en/admin` no longer is, with or without
  a format such as `.json`. A localized route no longer answers below it either: `/admin/posts`
  used to reach the route for `/posts`. A Regexp is also tried on the path without its format.
* Set `locales` and `locale_exclusive_paths` before you define routes: a localized route answers
  only the locales the app has at that point. That includes routes a subclass inherits.
* With both `:pt` and `:'pt-BR'`, `/pt-BR` is read as `:'pt-BR'`. It used to be read as `:pt`.
* A route with a param such as `:language` is localized like any other: `get('/:language')` used
  to answer `/en`, and now answers `/en/ruby`.
* AutoLocale builds its redirects with Padrino's `url`. If the web server or `config.ru` runs the
  app under a sub-path, set `RACK_BASE_URI` to that path, or the redirect from `/` and
  `switch_to_lang` leave it out.

### Breadcrumbs

* Captions are escaped (@basex, #35). This fixes CVE-2019-16145, cross-site scripting via a
  caption, in 0.2.0 and earlier: update if your captions hold text from users. If you stay on 0.2.0,
  escape that text yourself: `ERB::Util.html_escape(caption)`.
* `register` adds the helpers to the app's views (reported by @Signum, fixed by
  @dariocravero, #28).
* They no longer need ActiveSupport.

### ExceptionNotifier

* Nested params are filtered too (@kjin-, #22), as are cookies, authorization headers, the session,
  the raw form body and values in query strings. The path is reported as it is. Env entries that
  hold lists, hashes or other objects are left out.
* A report is sent when the request or the exception's message holds bytes that aren't valid UTF-8.

### AutoLocale

* The redirect from `/` and `switch_to_lang` keep the path an app is mounted at once, also with
  `RACK_BASE_URI` (@aprikip, #33).
* `switch_to_lang` replaces only the locale at the start of the path.
* A browser that asks for `ru-RU` gets `:ru` when the app has no `:ru_ru` (@aprikip, #29).
* Each app uses its own excluded paths, and Warden's `/unauthenticated` can be excluded (reported
  by @happycze, #34).

### Active Record

* `has_i18n_permalink` works on current Ruby versions, and each model keeps its own settings.
* `has_permalink`, `has_i18n_permalink` and `has_textile` work in subclasses.
* `has_locale` falls back to the default locale's column when the current locale has none
  (@WaYdotNET, #8).
