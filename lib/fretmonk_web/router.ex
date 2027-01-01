defmodule FretmonkWeb.Router do
  use FretmonkWeb, :router

  import FretmonkWeb.UserAuth,
    only: [fetch_current_scope: 2, put_locale: 2, put_no_store: 2, reject_pending_name: 2]

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {FretmonkWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope
    plug :put_locale
  end

  # Signed-in visitors skip the sign-in screen.
  pipeline :redirect_if_authenticated do
    plug FretmonkWeb.UserAuth, :redirect_if_authenticated
  end

  # Public pages whose address names Portuguese answer in Portuguese whatever the visitor's
  # preference; the session and the account language stay untouched.
  pipeline :pt_br_page do
    plug FretmonkWeb.Plugs.PageLanguage, "pt-BR"
  end

  # The buying addresses exist only while sales are open (spec 070, R-12): closed, they answer the
  # 404 of an unknown address. Listed before `:browser` and authentication in `pipe_through`, so a
  # signed-out visitor learns nothing either.
  pipeline :sales_open do
    plug FretmonkWeb.Plugs.RequireSalesOpen
  end

  # Signed-out visitors are sent to sign in; responses are never cached.
  pipeline :require_authenticated do
    plug FretmonkWeb.UserAuth, :require_authenticated
  end

  # The four plan addresses a visitor may read: never cached, 404 and noindex by availability
  # (spec 059, contracts/http-routes.md). Runs after :browser, which resolves the scope.
  pipeline :public_plan do
    plug :put_no_store
    plug FretmonkWeb.Plugs.PublicPlanGate
  end

  # The gallery list, readable with no session (spec 060): never cached, one opening counted per
  # client address in its own bucket, apart from the plan pages'. Runs after :browser.
  pipeline :gallery_list do
    plug :put_no_store
    plug FretmonkWeb.Plugs.GalleryListGate
  end

  # Machine-facing JSON that needs the session but no CSRF or layout.
  pipeline :auth_json do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :fetch_current_scope
    plug :put_locale
    plug :reject_pending_name
  end

  # The sign-out a device made offline, finished by the service worker (065, R-09). No CSRF token
  # is available there; the controller requires the `X-Fretmonk-Sign-Out: owed` header and a
  # same-origin `Sec-Fetch-Site` instead.
  pipeline :device_sign_out do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :fetch_current_scope
  end

  # Reads that must never be cached by the browser, a proxy or the service worker.
  pipeline :no_store do
    plug :put_no_store
  end

  # Device outbox facts: session cookie and CSRF token header, JSON in and out; the controller
  # answers 401 itself when signed out (practice-protocol.md § 2).
  pipeline :practice_json do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :protect_from_forgery
    plug :fetch_current_scope
    plug :put_locale
    plug :reject_pending_name
  end

  # Data export download: session cookie and CSRF token header; the controller answers 401
  # itself when signed out (contracts/http-export.md § 2).
  pipeline :export_download do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :protect_from_forgery
    plug :fetch_current_scope
    plug :put_locale
    plug :reject_pending_name
  end

  # Account deletion: session cookie and CSRF token header, JSON in and out; the controller
  # answers 401 itself when signed out (contracts/http-delete.md § 2).
  pipeline :account_delete do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :fetch_flash
    plug :protect_from_forgery
    plug :fetch_current_scope
    plug :put_locale
    plug :reject_pending_name
  end

  # Team templates API: Bearer token only; the session is never fetched.
  pipeline :team_api do
    plug :accepts, ["json"]
    plug FretmonkWeb.TeamAuth
  end

  # Team moderation: Bearer token only; refused credentials are recorded (research R-03).
  pipeline :team_moderation do
    plug :accepts, ["json"]

    plug FretmonkWeb.TeamAuth,
      on_refused: {FretmonkWeb.TeamModerationController, :record_refused}
  end

  # Machine-facing: no session, no CSRF, plain text.
  pipeline :health do
    plug :accepts, ["text"]
  end

  # Machine-facing: no session, JSON in and out.
  pipeline :health_json do
    plug :accepts, ["json"]
  end

  # The turn-off link of a reminder email (spec 063, contracts/http-routes.md § 2): readable with
  # no session and no sign-in side effect; the scope is fetched only for the top bar.
  pipeline :reminders_off do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_root_layout, html: {FretmonkWeb.Layouts, :root}
    plug :put_secure_browser_headers
    plug :fetch_current_scope
    plug :put_locale
    plug :put_no_store
  end

  # The stop link of the Pix reminder email (spec 070, contracts/http-routes.md § 5): the same
  # composition, plus the forgery check of the confirmation button's POST. Outside the sales gate.
  pipeline :pro_reminders_off do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_root_layout, html: {FretmonkWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope
    plug :put_locale
    plug :put_no_store
  end

  # One-click unsubscribe (RFC 8058, contracts/http-routes.md § 3): the mail provider posts with
  # no cookie, CSRF token or content negotiation.
  pipeline :reminders_one_click do
  end

  # Sending-service reports (spec 063, contracts/http-routes.md § 4): JSON in and out, no session,
  # no CSRF; the controller checks the basic-auth password. A body over 64 KB is refused.
  pipeline :email_webhook do
    plug :accepts, ["json"]
    plug FretmonkWeb.Plugs.BodyLimit, max: 64 * 1024
  end

  # Payment confirmations (spec 070, contracts/http-routes.md § 4): JSON, no session, no CSRF, no
  # sales gate; the controller verifies the signature over the raw body kept by the endpoint.
  pipeline :payment_webhook do
    plug FretmonkWeb.Plugs.BodyLimit, max: 256 * 1024
  end

  # Crawler files and the web app manifest: no session, CSRF, auth or locale; the same answer for everyone.
  pipeline :crawler do
  end

  scope "/", FretmonkWeb do
    pipe_through :health

    get "/health", HealthController, :show
  end

  scope "/", FretmonkWeb do
    pipe_through :reminders_off

    get "/reminders/off/:token", ReminderOffController, :show
  end

  scope "/", FretmonkWeb do
    pipe_through :pro_reminders_off

    get "/pro/reminders/off/:token", ProReminderOffController, :show
    post "/pro/reminders/off/:token", ProReminderOffController, :update
  end

  scope "/", FretmonkWeb do
    pipe_through :email_webhook

    post "/webhooks/email/postmark", EmailWebhookController, :create
  end

  scope "/", FretmonkWeb do
    pipe_through :payment_webhook

    post "/webhooks/payments/stripe", PaymentWebhookController, :create
  end

  scope "/", FretmonkWeb do
    pipe_through :reminders_one_click

    post "/reminders/off/:token", ReminderOffController, :one_click
  end

  scope "/", FretmonkWeb do
    pipe_through :crawler

    get "/robots.txt", CrawlerController, :robots
    get "/sitemap.xml", CrawlerController, :sitemap
    get "/manifest.webmanifest", AppManifestController, :show
  end

  scope "/", FretmonkWeb do
    pipe_through :browser

    get "/terms", PageController, :terms
    get "/privacy", PageController, :privacy
    get "/offline", PageController, :offline
  end

  scope "/pt-BR", FretmonkWeb do
    pipe_through [:browser, :pt_br_page]

    get "/terms", PageController, :terms
    get "/privacy", PageController, :privacy
  end

  scope "/pt-BR", FretmonkWeb do
    pipe_through [:browser, :pt_br_page, :redirect_if_authenticated]

    get "/", PageController, :landing
  end

  scope "/", FretmonkWeb do
    pipe_through [:browser, :redirect_if_authenticated]

    get "/", PageController, :landing
    get "/sign-in", PageController, :sign_in
    post "/sign-in/email", EmailSignInController, :create
    get "/sign-in/email/sent", EmailSignInController, :sent
  end

  # The display name step of a new email account: the gate of the other screens sends it here
  # and lets this one through (spec 066, contracts/http-routes.md "Name gate").
  scope "/", FretmonkWeb do
    pipe_through [:browser, :require_authenticated]

    live_session :name_step, on_mount: [{FretmonkWeb.UserAuth, :require_authenticated}] do
      live "/account/name", DisplayNameLive
    end
  end

  # The buying addresses share the frame's live session but pass the sales gate first, before the
  # sign-in check, so a closed shop looks like a missing page to everyone (spec 070, R-12).
  scope "/", FretmonkWeb do
    pipe_through :browser

    live_session :frame,
      on_mount: [{FretmonkWeb.UserAuth, :require_authenticated}, FretmonkWeb.FrameHooks],
      session: {FretmonkWeb.UserAuth, :client_session, []} do
      scope "/" do
        pipe_through :require_authenticated

        live "/practice", PracticeLive
        live "/exercises", ExercisesLive
        live "/exercises/new", ExerciseEditorLive, :new
        live "/exercises/:id", ExerciseEditorLive, :edit
        live "/progress", ProgressLive
        live "/account/export", DataExportLive
        live "/account/sign-in-methods", SignInMethodsLive
        live "/account/reminders", RemindersLive
        live "/account/delete", AccountDeleteLive

        # Spec 071: reachable whatever the sales state (an account that paid keeps its screen);
        # the LiveView applies the FR-001 access rule itself.
        live "/account/subscription", SubscriptionLive, :index
        live "/account/subscription/card/return", SubscriptionLive, :card_return
        live "/account/subscription/receipts/:id", SubscriptionReceiptLive, :show
      end

      scope "/" do
        pipe_through [:sales_open, :require_authenticated]

        live "/account/pro", ProLive, :index
        live "/account/pro/return", ProLive, :return
      end
    end
  end

  # The gallery list and a plan page may be read with no session (specs 060, 059): each has its
  # own live session, with the scope or nil, so /gallery -> plan is a full page load. Addresses
  # and filters are unchanged.
  scope "/", FretmonkWeb do
    pipe_through [:browser, :gallery_list]

    live_session :gallery_list,
      on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks],
      session: {FretmonkWeb.UserAuth, :visitor_session, []} do
      live "/gallery", GalleryLive, :index
    end
  end

  scope "/", FretmonkWeb do
    pipe_through [:browser, :public_plan]

    live_session :gallery_plan,
      on_mount: [{FretmonkWeb.UserAuth, :mount_current_scope}, FretmonkWeb.FrameHooks],
      session: {FretmonkWeb.UserAuth, :visitor_session, []} do
      live "/gallery/plans/:key", GalleryPlanLive, :show
      live "/gallery/plans/:key/exercises/:template_key", GalleryPlanLive, :exercise
      live "/gallery/publications/:id", GalleryPlanLive, :publication
      live "/gallery/publications/:id/exercises/:ref", GalleryPlanLive, :publication_exercise
    end
  end

  # The Portuguese addresses of the two team-plan pages (spec 061): the same gate and the same
  # LiveView, with the language forced by the address. Community publications get no twin.
  scope "/pt-BR", FretmonkWeb do
    pipe_through [:browser, :pt_br_page, :public_plan]

    live_session :gallery_plan_pt_br,
      on_mount: [
        {FretmonkWeb.UserAuth, :mount_current_scope},
        {FretmonkWeb.UserAuth, {:page_language, "pt-BR"}},
        FretmonkWeb.FrameHooks
      ],
      session: {FretmonkWeb.UserAuth, :visitor_session, []} do
      live "/gallery/plans/:key", GalleryPlanLive, :show
      live "/gallery/plans/:key/exercises/:template_key", GalleryPlanLive, :exercise
    end
  end

  # The Plan screen has its own session so every exit goes through a full page load that
  # the leave guard can intercept (R-13).
  scope "/", FretmonkWeb do
    pipe_through [:browser, :require_authenticated]

    live_session :plan,
      on_mount: [{FretmonkWeb.UserAuth, :require_authenticated}, FretmonkWeb.FrameHooks] do
      live "/plan", PlanLive, :index
      live "/plan/:id", PlanLive, :show
      live "/plan/:id/publish", PublishPlanLive, :new
      live "/plan/:id/publish/update", PublishPlanLive, :update
      live "/plans", PlansLive, :index
    end
  end

  scope "/", FretmonkWeb do
    pipe_through :practice_json

    post "/practice/facts", PracticeFactController, :create
    post "/metrics/feature-use", FeatureUseController, :create, log: false
  end

  # The week the device keeps for starting practice with no connection (065); answers 401 itself.
  scope "/", FretmonkWeb do
    pipe_through [:auth_json, :no_store]

    get "/practice/week", PracticeWeekController, :show, log: false
  end

  scope "/", FretmonkWeb do
    pipe_through [:browser, :require_authenticated]

    # Spec 072: dismisses the opening announcement of the shell; renders no page.
    post "/account/trial-announcement/dismiss", TrialAnnouncementController, :dismiss
  end

  scope "/", FretmonkWeb do
    pipe_through :export_download

    post "/account/export", DataExportController, :create
  end

  scope "/", FretmonkWeb do
    pipe_through :account_delete

    post "/account/delete", AccountDeleteController, :create
  end

  scope "/team", FretmonkWeb do
    pipe_through :team_api

    put "/templates", TeamTemplateController, :update, log: false
    get "/templates/changes", TeamTemplateController, :changes, log: false
    put "/content", TeamContentController, :update, log: false
    get "/plans/changes", TeamContentController, :plan_changes, log: false
    get "/metrics", TeamMetricsController, :index, log: false
  end

  scope "/team", FretmonkWeb do
    pipe_through :team_moderation

    get "/publications/:id/reports", TeamModerationController, :reports, log: false
    post "/publications/:id/withdraw", TeamModerationController, :withdraw, log: false
    post "/publications/:id/restore", TeamModerationController, :restore, log: false
    get "/moderation/records", TeamModerationController, :records, log: false
  end

  # Signing out works signed in or out (idempotent), so it sits outside the gate.
  scope "/", FretmonkWeb do
    pipe_through :browser

    delete "/sign-out", SessionController, :delete
  end

  scope "/", FretmonkWeb do
    pipe_through :device_sign_out

    post "/sign-out/device", SessionController, :owed_sign_out, log: false
  end

  # The sign-in flow runs in the popup; the outcome page is controller-rendered.
  scope "/", FretmonkWeb do
    pipe_through :browser

    get "/auth/google", AuthController, :request
    get "/auth/google/callback", AuthController, :callback
    get "/auth/email/open", EmailLinkController, :open
    post "/auth/email/open", EmailLinkController, :confirm
  end

  scope "/", FretmonkWeb do
    pipe_through :auth_json

    get "/auth/status", AuthController, :status
  end

  # The simulated Google consent screen, compiled only into dev, test and e2e builds.
  if Application.compile_env(:fretmonk, :simulated_google, false) do
    scope "/__simulated_google", FretmonkWeb do
      pipe_through :browser

      get "/authorize", SimulatedGoogleController, :authorize
      post "/authorize", SimulatedGoogleController, :decide
    end
  end

  # The simulated payment company's hosted card page, compiled only with the simulated payments.
  if Application.compile_env(:fretmonk, :simulated_payments, false) do
    scope "/__simulated_payments", FretmonkWeb do
      pipe_through :browser

      get "/checkout/:session", SimulatedPaymentsController, :checkout
      post "/checkout/:session/decide", SimulatedPaymentsController, :decide
    end
  end

  # Routes that always raise, compiled only in the test environment.
  if Application.compile_env(:fretmonk, :test_routes, false) do
    scope "/__test__", FretmonkWeb do
      pipe_through :browser

      get "/boom", BoomController, :show
      live "/boom_live", BoomLive
      post "/sign-in-failures", TestSupportController, :sign_in_failures
      get "/reminders/off-link", TestSupportController, :reminders_off_link
      post "/session/age", TestSupportController, :age_session
      post "/exercises/seed", TestSupportController, :seed_exercises
      post "/exercises/fail-next-save", TestSupportController, :fail_next_save
      post "/exercises/fail-next-delete", TestSupportController, :fail_next_delete
      post "/plans/fail-next-change", TestSupportController, :fail_next_plan_change
      post "/account/fail-next-theme-save", TestSupportController, :fail_next_theme_save
      post "/account/fail-next-export", TestSupportController, :fail_next_export
      post "/account/delay-next-export", TestSupportController, :delay_next_export
      post "/account/fail-next-delete", TestSupportController, :fail_next_account_delete
      post "/account/delay-next-delete", TestSupportController, :delay_next_account_delete
      post "/locale/pseudo", TestSupportController, :set_pseudo_locale
      post "/account/fail-next-locale-save", TestSupportController, :fail_next_locale_save
      post "/plans/fail-next-copy", TestSupportController, :fail_next_copy
      post "/plans/seed-copies", TestSupportController, :seed_copies
      post "/plans/seed", TestSupportController, :seed_plan
      post "/plans/seed-many", TestSupportController, :seed_many_plans
      post "/publications/signed-in-only", TestSupportController, :signed_in_only
      post "/practice/fail-next-fact", TestSupportController, :fail_next_practice_fact
      post "/metrics/fail-next-feature-use", TestSupportController, :fail_next_feature_use
      get "/metrics/feature-use", TestSupportController, :feature_use
      post "/loads/fail-next", TestSupportController, :fail_next_load
      post "/loads/delay-next", TestSupportController, :delay_next_load
      get "/practice/sessions", TestSupportController, :practice_sessions
      post "/practice/sessions/seed", TestSupportController, :seed_practice_sessions
      get "/practice/tempo-entries", TestSupportController, :practice_tempo_entries
      post "/practice/tempo-entries/seed", TestSupportController, :seed_tempo_entries
      get "/youtube/thumb/:id/mqdefault.jpg", TestSupportController, :youtube_thumb
      post "/tier", TestSupportController, :set_tier
      post "/sales", TestSupportController, :set_sales
      post "/billing/paid-until", TestSupportController, :set_paid_until
      post "/billing/trial", TestSupportController, :set_trial
      post "/billing/trial-sweep", TestSupportController, :trial_sweep
      post "/billing/launch/open", TestSupportController, :launch_open
      post "/billing/launch/close", TestSupportController, :launch_close
      post "/billing/cancel-in-product", TestSupportController, :cancel_in_product
      get "/billing/pix-reminder-link", TestSupportController, :pix_reminder_link

      # The payment company's side exists only with the simulated payments (spec 070, R-01).
      if Application.compile_env(:fretmonk, :simulated_payments, false) do
        post "/payments/confirm", TestSupportController, :confirm_payment
        post "/payments/forged", TestSupportController, :forge_payment
        post "/payments/down", TestSupportController, :payments_down
        post "/payments/expire", TestSupportController, :expire_payment

        # Spec 071 (contracts/http-routes.md § Test-support routes)
        post "/billing/renewal-failed", TestSupportController, :billing_renewal_failed
        post "/billing/renewal-paid", TestSupportController, :billing_renewal_paid
        post "/billing/advance", TestSupportController, :billing_advance
        post "/billing/card-change", TestSupportController, :billing_card_change
        post "/billing/state-mismatch", TestSupportController, :billing_state_mismatch
        get "/billing/emails", TestSupportController, :billing_emails
        get "/billing/company-calls", TestSupportController, :billing_company_calls
      end

      post "/seed/exercises", TestSupportController, :seed_free_exercises
      post "/seed/plans", TestSupportController, :seed_free_plans
      post "/seed/clips", TestSupportController, :seed_free_clips
      post "/seed/history", TestSupportController, :seed_free_history
    end

    # The oEmbed client asks for JSON, which the browser pipeline would refuse.
    scope "/__test__", FretmonkWeb do
      pipe_through :health_json

      get "/youtube/oembed", TestSupportController, :youtube_oembed
      post "/public-plan-limiter/exhaust", TestSupportController, :exhaust_public_plan_limit
      post "/team/identities", TestSupportController, :grant_team_identity
      post "/team/identities/revoke", TestSupportController, :revoke_team_identity
      post "/team/starter-content", TestSupportController, :apply_starter_content
      delete "/team/templates", TestSupportController, :reset_templates
      post "/team/starter-plans", TestSupportController, :apply_starter_plans
      post "/gallery/seed-many", TestSupportController, :seed_many_gallery_plans
      delete "/team/plans", TestSupportController, :reset_plans
      post "/reminders/clock", TestSupportController, :reminders_clock
      post "/reminders/dispatch", TestSupportController, :reminders_dispatch
      post "/reminders/mailbox/fail", TestSupportController, :reminders_mailbox_fail
      post "/reminders/mailbox/recover", TestSupportController, :reminders_mailbox_recover
      post "/reminders/mailbox/reject", TestSupportController, :reminders_mailbox_reject
      post "/sign-in-methods/age-proofs", TestSupportController, :age_proofs
      post "/sign-in-methods/fail-notices", TestSupportController, :fail_notices
      post "/reminders/report", TestSupportController, :reminders_report
      post "/sign-in/email-account", TestSupportController, :email_account
      post "/sign-in/links/age", TestSupportController, :age_sign_in_links
      get "/reminders/mailbox", TestSupportController, :reminders_mailbox
      delete "/reminders/mailbox", TestSupportController, :reminders_mailbox_clear
      post "/reports/channel", TestSupportController, :report_channel
      post "/reports/channel/fail", TestSupportController, :report_channel_fail
      post "/reports/channel/recover", TestSupportController, :report_channel_recover
      get "/reports/channel/deliveries", TestSupportController, :report_channel_deliveries
      delete "/reports/channel/deliveries", TestSupportController, :report_channel_clear
      post "/reports/age", TestSupportController, :age_reports
    end
  end
end
