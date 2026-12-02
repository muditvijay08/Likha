import { createClient, type SupabaseClient } from "@supabase/supabase-js";
import type { BirthInput, EngineCheck } from "./types";
import type { AdminApi, SafetyNow, Ai, Keys, Me, MfaState, Model, TestResult, Overview, UserList, UserDetail, ModAction, TokenInfo, ReportRow, ReportDetail, Appeal,
  SelfieQueue, AdminEvent, AdminEventStatus, EventInsights, Payments, ReadingRow, ReadingContent, Tickets, Ticket, Grievances, GrievanceReport, DataRequest, Maasi, Candidate,
  SettingValue, SettingVersion, Cities, CupidAdmin, AiSpend, Fraud, Health, Team, AuditRow,
  Pricing, Catalog, Flag, Consents, Content, AppString, Security, AiCeo, Verification, PhotoQueue, SecurityAudit, PushStats, Social, SocialPlatform } from "./types";

const FRIENDLY: [RegExp, string][] = [
  [/not allowed/, "You don't have permission for this."],
  [/Signups not allowed|User not found/, "This email isn't on the Likha team."],
  [/Token has expired or is invalid/, "That code didn't work or has expired."],
];
function fail(error: { message: string } | null) {
  if (!error) return;
  const f = FRIENDLY.find(([re]) => re.test(error.message));
  throw new Error(f ? f[1] : error.message.replace(/^.*?ERROR:\s*/, ""));
}

export class SupabaseAdmin implements AdminApi {
  readonly demo = false;
  private sb: SupabaseClient;
  constructor(url: string, key: string) {
    this.sb = createClient(url, key, { auth: { persistSession: true, autoRefreshToken: true, storageKey: "likha-admin-auth" } });
  }
  private async rpc<T>(fn: string, args: Record<string, unknown> = {}): Promise<T> {
    const { data, error } = await this.sb.rpc(fn, args); fail(error); return data as T;
  }
  private async fn<T>(body: Record<string, unknown>, name = "admin-keys"): Promise<T> {
    const { data, error } = await this.sb.functions.invoke(name, { body });
    if (error) {
      let msg = "The test didn't run. Try again.";
      try { const j = await (error as { context?: Response }).context?.json(); if (j?.error) msg = j.error; } catch { /* keep */ }
      throw new Error(msg);
    }
    return data as T;
  }

  async sendCode(email: string) { const { error } = await this.sb.auth.signInWithOtp({ email, options: { shouldCreateUser: false } }); fail(error); }
  async verifyCode(email: string, code: string) { const { error } = await this.sb.auth.verifyOtp({ email, token: code, type: "email" }); fail(error); }
  async mfaState(): Promise<MfaState> {
    const { data: aal } = await this.sb.auth.mfa.getAuthenticatorAssuranceLevel();
    const { data: f } = await this.sb.auth.mfa.listFactors();
    return { level: (aal?.currentLevel as MfaState["level"]) ?? null, factorId: f?.totp?.find((x) => x.status === "verified")?.id ?? null };
  }
  async enrollMfa() {
    const { data, error } = await this.sb.auth.mfa.enroll({ factorType: "totp", friendlyName: `Likha admin ${new Date().toISOString().slice(0, 10)}` });
    fail(error);
    return { factorId: data!.id, qr: data!.totp.qr_code, secret: data!.totp.secret };
  }
  async verifyMfa(factorId: string, code: string) { const { error } = await this.sb.auth.mfa.challengeAndVerify({ factorId, code }); fail(error); }
  async me() { return (await this.rpc<Me | null>("admin_me")) ?? null; }
  async signOut() { await this.sb.auth.signOut(); }

  async keys() { return this.rpc<Keys>("admin_keys"); }
  async setKey(key: string, mode: string, value: string) { await this.rpc("admin_set_key", { p_key: key, p_mode: mode, p_value: value }); }
  async clearKey(key: string, mode: string) { await this.rpc("admin_clear_key", { p_key: key, p_mode: mode }); }
  async setPaymentsMode(mode: "test" | "live", confirm: string) { await this.rpc("admin_set_payments_mode", { p_mode: mode, p_confirm: confirm }); }
  async testKey(key: string, mode: string) { return this.fn<TestResult>({ action: "test_key", key, mode }); }

  async ai() { return this.rpc<Ai>("admin_ai"); }
  async setFeatureModel(feature: string, model: string, fallback: string | null) {
    await this.rpc("admin_set_feature_model", { p_feature: feature, p_model: model, p_fallback: fallback });
  }
  async saveModel(m: Pick<Model, "model" | "provider" | "kind" | "label" | "input" | "output" | "per_image" | "note" | "active">) {
    await this.rpc("admin_upsert_model", { p_model: m.model, p_provider: m.provider, p_kind: m.kind, p_label: m.label, p_input: m.input,
      p_output: m.output, p_per_image: m.per_image, p_note: m.note, p_active: m.active });
  }
  async testModel(model: string) { return this.fn<TestResult>({ action: "test_model", model }); }

  // ---------------------------------------------------------------- daily work
  async overview() { return this.rpc<Overview>("admin_overview"); }
  async safetyNow() { return this.rpc<SafetyNow>("admin_safety_now"); }
  async safetyAlertHandled(id: number, note: string) { await this.rpc("admin_safety_alert_handled", { p_id: id, p_note: note }); }
  async users(query: string, filter: string) { return this.rpc<UserList>("admin_users", { p_query: query || null, p_filter: filter }); }
  async user(id: string) { return this.rpc<UserDetail>("admin_user", { p_user: id }); }
  async adjustCredits(user: string, delta: number, reason: string, idem?: string) { return this.rpc<number>("admin_adjust_credits", { p_user: user, p_delta: delta, p_reason: reason, p_idem: idem ?? null }); }
  async setTier(user: string, tier: string, days: number, reason: string) { await this.rpc("admin_set_tier", { p_user: user, p_tier: tier, p_days: days, p_reason: reason }); }
  async moderate(user: string, action: ModAction, reason: string, days: number | null) { await this.rpc("moderate_user", { p_user: user, p_action: action, p_reason: reason, p_days: days }); }
  async revealBirth(user: string, reason: string) { return this.rpc<Record<string, unknown> | null>("reveal_birth_details", { p_user: user, p_reason: reason }); }
  async lookupToken(token: string) { return (await this.rpc<TokenInfo | null>("admin_lookup_token", { p_token: token })) ?? null; }
  async reports(status: "open" | "closed") { return this.rpc<ReportRow[]>("admin_reports", { p_status: status }); }
  async report(id: string) { return this.rpc<ReportDetail>("admin_report", { p_id: id }); }
  async resolveReport(id: string, outcome: "resolved" | "dismissed", note: string, action: ModAction | null, days: number | null) {
    await this.rpc("admin_resolve_report", { p_id: id, p_outcome: outcome, p_note: note, p_action: action, p_days: days });
  }
  async appeals() { return this.rpc<Appeal[]>("admin_appeals"); }
  async decideAppeal(id: string, overturn: boolean, note: string) { await this.rpc("admin_decide_appeal", { p_appeal: id, p_overturn: overturn, p_note: note }); }
  async selfies() { return this.rpc<SelfieQueue>("admin_selfie_queue"); }
  async events(status: AdminEventStatus) { return (await this.rpc<AdminEvent[]>("admin_events", { p_status: status })) ?? []; }
  async decideEvent(id: string, approve: boolean, reason?: string | null) { await this.rpc("admin_event_decide", { p_event: id, p_approve: approve, p_reason: reason ?? null }); }
  async eventInsights(days: number) { return this.rpc<EventInsights>("admin_event_insights", { p_days: days }); }
  async decideSelfie(id: string, decision: "approve" | "retry" | "reject", reason?: string) { await this.rpc("admin_selfie_decide", { p_check: id, p_decision: decision, p_reason: reason ?? null }); }
  async payments(filter: string, query: string) { return this.rpc<Payments>("admin_payments", { p_filter: filter, p_query: query || null }); }
  async recheckPayment(id: string) { return this.fn<{ ok: boolean; note: string }>({ action: "recheck_payment", payment_id: id }, "admin-ops"); }
  async refund(user: string, method: "credits" | "bank", reason: string, credits: number | null, amountPaise: number | null, payment: string | null) {
    await this.rpc("team_refund", { p_user: user, p_method: method, p_reason: reason, p_credits: credits, p_amount_paise: amountPaise, p_payment: payment });
  }
  async approveRefund(id: string) { await this.rpc("approve_refund", { p_refund: id }); }
  async sendRefund(id: string) { return this.fn<{ ok: boolean; note: string }>({ action: "send_refund", refund_id: id }, "admin-ops"); }
  async readings(filter: "problems" | "all", user?: string) { return this.rpc<ReadingRow[]>("admin_readings", { p_filter: filter, p_user: user ?? null }); }
  async readingContent(id: string) { return this.rpc<ReadingContent>("admin_reading", { p_id: id }); }
  async rewriteReading(id: string, reason: string) { await this.rpc("admin_rewrite_reading", { p_id: id, p_reason: reason }); }
  async refundReading(id: string, reason: string) { await this.rpc("admin_refund_reading", { p_id: id, p_reason: reason }); }
  async tickets(status: "open" | "closed") { return this.rpc<Tickets>("admin_tickets", { p_status: status }); }
  async ticket(id: string) { return this.rpc<Ticket>("admin_ticket", { p_id: id }); }
  async replyTicket(id: string, body: string, status: "in_progress" | "waiting_user" | "resolved", draftId: number | null) {
    await this.rpc("admin_reply_ticket", { p_id: id, p_body: body, p_status: status, p_draft: draftId });
  }
  async grievances() { return this.rpc<Grievances>("admin_grievances"); }
  async ackGrievance(id: string, owner: string | null, message: string) { await this.rpc("admin_grievance_ack", { p_id: id, p_owner: owner, p_message: message }); }
  async resolveGrievance(id: string, resolution: string) { await this.rpc("admin_grievance_resolve", { p_id: id, p_resolution: resolution }); }
  async grievanceReport(month: string) { return this.rpc<GrievanceReport>("admin_grievance_report", { p_month: month }); }
  async dataRequests() { return this.rpc<DataRequest[]>("admin_data_requests"); }
  async exportUser(requestId: string) { return this.rpc<Record<string, unknown>>("admin_export_user", { p_request: requestId }); }
  async eraseUser(user: string, requestId: string) { return this.rpc<Record<string, unknown>>("erase_user", { p_user: user, p_request: requestId }); }
  async closeDataRequest(id: string, note: string) { await this.rpc("admin_close_data_request", { p_id: id, p_note: note }); }
  async maasi() { return this.rpc<Maasi>("admin_maasi"); }
  async maasiCandidates(user: string) { return this.rpc<Candidate[]>("admin_maasi_candidates", { p_user: user }); }
  async addMaasiPick(user: string, pick: string, note: string) { await this.rpc("admin_add_maasi_pick", { p_user: user, p_pick: pick, p_note: note }); }
  async removeMaasiPick(id: string) { await this.rpc("admin_remove_maasi_pick", { p_id: id }); }
  async social(week?: string) { return this.rpc<Social>("admin_social", { p_week: week ?? null }); }
  async socialEdit(id: string, captions: Record<string, string>, card: { headline: string; sub?: string }, platforms: SocialPlatform[], video: boolean) {
    const r = await this.rpc<{ redraw: boolean }>("admin_social_edit", { p_id: id, p_captions: captions, p_card: card, p_platforms: platforms, p_video: video });
    if (r.redraw) await this.socialRender(id).catch(() => {});
    return r;
  }
  async socialDecide(id: string, status: "approved" | "dropped" | "draft", note?: string) { await this.rpc("admin_social_decide", { p_id: id, p_status: status, p_note: note ?? null }); }
  async socialApproveWeek(week: string) { return this.rpc<number>("admin_social_approve_week", { p_week: week }); }
  private async social_fn<T>(body: Record<string, unknown>): Promise<T> {
    const { data, error } = await this.sb.functions.invoke("social-worker", { body });
    if (error) {
      let msg = "That didn't work. Try again in a minute.";
      try { const j = await (error as { context?: Response }).context?.json(); if (j?.error) msg = j.error; } catch { /* keep */ }
      throw new Error(msg);
    }
    return data as T;
  }
  async socialPlan(week: string) { return this.social_fn<{ saved: number; writer: string }>({ action: "plan", week, force: true }); }
  async socialRender(id: string) { await this.social_fn({ action: "render", id }); }
  async photoUrl(path: string | null, bucket: "photos" | "selfies" = "photos") {
    if (!path) return null;
    const { data } = await this.sb.storage.from(bucket).createSignedUrl(path, 600);
    return data?.signedUrl ?? null;
  }

  // ---------------------------------------------------------------- growth and control
  async settings(keys: string[]) { return this.rpc<Record<string, SettingValue>>("admin_settings", { p_keys: keys }); }
  async saveSettings(changes: Record<string, unknown>, note: string) { return this.rpc<number>("admin_set_settings", { p_changes: changes, p_note: note }); }
  async settingHistory(key: string) { return this.rpc<SettingVersion[]>("admin_setting_history", { p_key: key }); }
  async cities() { return this.rpc<Cities>("admin_cities"); }
  async saveCity(c: { slug: string; name: string; state: string | null; country: string; lat: number | null; lng: number | null; timezone: string; threshold: number; min_women: number; min_complete: number }) {
    await this.rpc("admin_save_city", { p_slug: c.slug, p_name: c.name, p_state: c.state, p_country: c.country, p_lat: c.lat, p_lng: c.lng, p_tz: c.timezone,
      p_threshold: c.threshold, p_min_women: c.min_women, p_min_complete: c.min_complete });
  }
  async setCityStatus(slug: string, status: "locked" | "waitlist", reason: string) { await this.rpc("admin_set_city_status", { p_slug: slug, p_status: status, p_reason: reason }); }
  async scheduleUnlock(slug: string, at: string | null, override: string | null) { await this.rpc("admin_schedule_unlock", { p_slug: slug, p_at: at, p_override: override }); }
  async unlockNow(slug: string) { return this.rpc<{ notified: number }>("unlock_city", { p_slug: slug }); }
  async cupidAdmin() { return this.rpc<CupidAdmin>("admin_cupid"); }
  async decideEarning(id: string, approve: boolean, note: string) { await this.rpc("decide_cupid_earning", { p_earning: id, p_approve: approve, p_note: note }); }
  async decideKyc(cupid: string, verified: boolean, reason: string | null) { await this.rpc("decide_cupid_kyc", { p_cupid: cupid, p_verified: verified, p_reason: reason }); }
  async decidePayout(id: string, approve: boolean, reason: string | null) { await this.rpc("approve_cupid_payout", { p_payout: id, p_approve: approve, p_reason: reason }); }
  async setCupid(user: string, status: "active" | "paused" | "banned", reason: string) { await this.rpc("set_cupid", { p_user: user, p_status: status, p_reason: reason }); }
  async makePartner(user: string, signupPaise: number | null, firstPaidPaise: number | null, reason: string) {
    const id = user.startsWith("#") ? (await this.users(user, "all")).rows.find((r) => r.short_id.toLowerCase() === user.toLowerCase())?.id : user;
    if (!id) throw new Error("No member with that #ID.");
    await this.rpc("admin_make_partner", { p_user: id, p_signup_paise: signupPaise, p_first_paid_paise: firstPaidPaise, p_reason: reason });
  }
  async cupidTds(fy: string) { return this.rpc<Awaited<ReturnType<AdminApi["cupidTds"]>>>("admin_cupid_tds", { p_fy: fy }); }
  async aiSpend() { return this.rpc<AiSpend>("admin_ai_spend"); }
  async pauseFreeAi(pause: boolean, reason: string) { await this.rpc("admin_pause_free_ai", { p_pause: pause, p_reason: reason }); }
  async setAiUserLimit(user: string, daily: number | null, monthly: number | null, blocked: boolean, reason: string) {
    await this.rpc("set_ai_user_limit", { p_user: user, p_daily_paise: daily, p_monthly_paise: monthly, p_blocked: blocked, p_reason: reason });
  }
  async aiCalls(days: number) { return this.rpc<Record<string, unknown>[]>("admin_ai_calls", { p_days: days }); }
  async fraud() { return this.rpc<Fraud>("admin_fraud"); }
  async scanFraud() { return this.rpc<number>("admin_scan_fraud"); }
  async decideFraud(id: string, action: "ban_all" | "keep_oldest" | "remove_bonuses" | "not_fraud", reason: string) { await this.rpc("admin_fraud_decide", { p_case: id, p_action: action, p_reason: reason }); }
  async health() { return this.rpc<Health>("admin_health"); }
  async saveIncident(id: string | null, title: string, impact: string, status: "open" | "watching" | "fixed", note: string) {
    await this.rpc("admin_incident", { p_id: id, p_title: title, p_impact: impact, p_status: status, p_note: note });
  }
  async team() { return this.rpc<Team>("admin_team"); }
  async setMember(user: string, role: string, active: boolean, reason: string) { await this.rpc("admin_set_member", { p_user: user, p_role: role, p_active: active, p_reason: reason }); }
  async setRolePermission(role: string, perm: string, on: boolean, reason: string) { await this.rpc("admin_set_role_permission", { p_role: role, p_perm: perm, p_on: on, p_reason: reason }); }
  async inviteMember(email: string, name: string, role: string) { return this.fn<{ ok: boolean; note: string }>({ action: "invite_member", email, name, role }, "admin-ops"); }
  async audit(query: string, actor: string | null, before: number | null) { return this.rpc<AuditRow[]>("admin_audit", { p_query: query || null, p_actor: actor, p_limit: 100, p_before: before }); }

  // ---------------------------------------------------------------- settings and AI CEO
  async unusedSettings() { return this.rpc<string[]>("admin_unused_settings"); }
  async restoreSetting(key: string, version: number, note: string) { await this.rpc("admin_restore_setting", { p_key: key, p_version: version, p_note: note }); }
  async clearPolicyReview(doc: string) { await this.rpc("admin_clear_policy_review", { p_doc: doc }); }
  async pricing() { return this.rpc<Pricing>("admin_pricing"); }
  async savePricing(catalog: Catalog, note: string) { await this.rpc("admin_save_pricing", { p_catalog: catalog, p_note: note }); }
  async restorePricing(id: number, note: string) { await this.rpc("admin_restore_pricing", { p_version: id, p_note: note }); }
  async flags() { return this.rpc<Flag[]>("admin_flags"); }
  async saveFlag(key: string, enabled: boolean, rollout: number, cities: string[], note: string) {
    await this.rpc("admin_save_flag", { p_key: key, p_enabled: enabled, p_rollout: rollout, p_cities: cities, p_note: note });
  }
  async testMessage(text: string, early: boolean) { return this.rpc<{ held: boolean; reason: string }>("admin_test_message", { p_text: text, p_early: early }); }
  async consents() { return this.rpc<Consents>("admin_consents"); }
  async publishConsent(key: string, version: string, title: string, body: string, required: boolean, note: string) {
    await this.rpc("admin_publish_consent", { p_key: key, p_version: version, p_title: title, p_body: body, p_required: required, p_note: note });
  }
  async content() { return this.rpc<Content>("admin_content"); }
  async strings(query: string, missingHindi: boolean) { return this.rpc<AppString[]>("admin_strings", { p_query: query || null, p_missing_hindi: missingHindi }); }
  async saveStrings(strings: Record<string, { en: string; hi?: string | null }>, note: string) { return this.rpc<number>("admin_save_strings", { p_strings: strings, p_note: note }); }
  async saveContent(kind: string, row: Record<string, unknown>, note: string) { await this.rpc("admin_save_content", { p_kind: kind, p_row: row, p_note: note }); }
  async security() { return this.rpc<Security>("admin_security"); }
  async aiCeo() { return this.rpc<AiCeo>("admin_ai_ceo"); }
  async decideApproval(id: string, approve: boolean) { await this.rpc("decide_approval", { p_id: id, p_approve: approve }); }
  async undoAgentAction(id: number, reason: string) { await this.rpc("admin_undo_agent_action", { p_audit: id, p_reason: reason }); }
  async saveAgent(key: string, acting: boolean, canDo: string[], needs: string[], never: string[], limits: Record<string, number>, note: string) {
    await this.rpc("admin_save_agent", { p_key: key, p_acting: acting, p_can_do: canDo, p_needs: needs, p_never: never, p_limits: limits, p_note: note });
  }
  async agentsControl(mode: string, reason: string) { await this.rpc("admin_agents_control", { p_mode: mode, p_reason: reason }); }
  async aiEmergency(stop: boolean, reason: string) { await this.rpc("admin_ai_emergency", { p_stop: stop, p_reason: reason }); }
  async session() { return this.rpc<{ idle_minutes: number }>("admin_session"); }
  async verification() { return this.rpc<Verification>("admin_verification"); }
  async setVerification(check: string, mode: string, url: string | null, note: string) { await this.rpc("admin_set_verification", { p_check: check, p_mode: mode, p_url: url, p_note: note }); }
  async testVerification(check: string) { return this.fn<{ ok: boolean; note: string }>({ action: "test_verify", check }, "admin-ops"); }
  async engineCheck(boy: BirthInput, girl: BirthInput) { return this.fn<EngineCheck>({ action: "engine_check", boy, girl }, "admin-ops"); }
  async pushStats() { return this.rpc<PushStats>("admin_push_stats"); }
  async securityAudit() { return this.rpc<SecurityAudit>("admin_security_audit"); }
  async photoQueue() { return this.rpc<PhotoQueue>("admin_photo_queue"); }
  async decidePhoto(id: string, approve: boolean, reason: string | null) { await this.rpc("admin_photo_decide", { p_photo: id, p_approve: approve, p_reason: reason }); }
}
