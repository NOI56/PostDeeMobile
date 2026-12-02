// Test-only harness: runs the shipped admin browser script (web/admin.js) and
// extension page files in node:vm against a small fake DOM and a stubbed
// fetch, with the local preview token instead of real sign-in. No DOM library,
// network, database or wall-clock sleep is involved.
//
// Why `.mts`: tsconfig.build.json compiles only `src/**/*.ts`, so this file never
// reaches dist; vitest collects only `*.test.*`/`*.spec.*`, so it is not an empty
// test file; it is still type-checked because the tests import it. (ESLint's
// `src/**/*.ts` rule set does not cover `.mts`.)
//
// Exported API
//   reply(data, status = 200): AdminReply      fetch Response stand-in; json() -> data, text() -> String(data)
//   deferred<T>(): { promise, resolve, reject } a promise you settle from the test
//   flush(): Promise<void>                      drains pending microtasks (no timers)
//   TestNode / TestElement / TestDocument       the fake DOM (textContent, querySelector(All) with
//                                               tag, .class, #id, [attr] and [attr=value] selectors,
//                                               value/disabled, click(), emit(event), focus())
//   openAdminBrowser(options?): Promise<AdminBrowser>
//     options.pageFiles    file names in ./web/ (e.g. 'admin-costs.js') run in order before admin.js
//     options.pageScripts  raw classic-script sources run before admin.js (after pageFiles)
//     options.pages        page objects pushed onto globalThis.PostDeeAdminPages before any script
//     options.role         'OWNER' (default) | 'VIEWER';  options.environment  default 'LOCAL'
//     options.routes       { 'costs/summary': handler } or { 'POST costs/rates': handler }; a
//                          method-specific key wins. handler(request) returns an AdminReply (or a
//                          promise of one). Defaults answer session, support/pending-count, view and member.
//     options.signIn       default true: runs login() and flush() before returning
//   AdminBrowser
//     document, app (the #app element), global (the vm context object)
//     controls             { login, logout, load, navigate, refreshData, openMember, render } from admin.js
//     state()              { view, busy, error, success, refreshFailed } read from admin.js
//     requests             every API request: { method, path, body, signal } (path without /admin/api/)
//     requestsTo(path)     the requests for one path
//     route(key, handler)  add or replace a handler after start
//     text()               the whole page text;  query(selector) / queryAll(selector) inside #app
//     button(text)         the button whose text is exactly `text` (throws if missing); findButton -> null
//     navLabels()          the sidebar labels in order;  clickNav(label) clicks one and awaits its load
//
// Timers and Date are read from globalThis when openAdminBrowser is called, so call
// vi.useFakeTimers() first when the test drives the 60-second refresh.
//
// Usage:
//   vi.useFakeTimers();
//   const ui = await openAdminBrowser({ pageFiles: ['admin-costs.js'],
//     routes: { 'costs/summary': () => reply({ rows: [], asOf: new Date().toISOString() }) } });
//   await ui.clickNav('ต้นทุนและกำไร');
//   expect(ui.text()).toContain('ต้นทุน'); expect(ui.requestsTo('costs/summary')).toHaveLength(1);
import { readFile } from 'node:fs/promises';
import { createContext, runInContext } from 'node:vm';
import { vi } from 'vitest';

export class TestNode {
  children: TestNode[] = [];
  text = '';
  get textContent(): string { return this.text + this.children.map(child => child.textContent).join(''); }
  set textContent(value: string) { this.text = value; this.children = []; }
  append(...children: (TestNode | string)[]) {
    this.children.push(...children.map(child => typeof child === 'string' ? Object.assign(new TestNode(), { text: child }) : child));
  }
  replaceChildren(...children: (TestNode | string)[]) { this.children = []; this.append(...children); }
}
export class TestElement extends TestNode {
  attributes = new Map<string, string>();
  listeners = new Map<string, ((event: Record<string, unknown>) => unknown)[]>();
  value = '';
  disabled = false;
  inert = false;
  hidden = false;
  checked = false;
  selectionStart = 0;
  selectionEnd = 0;
  scrollTop = 0;
  scrollHeight = 0;
  clientHeight = 0;
  constructor(readonly tagName: string, private readonly document: TestDocument) { super(); }
  get className() { return this.attributes.get('class') ?? ''; }
  set className(value: string) { this.attributes.set('class', value); }
  classList = {
    add: (value: string) => { this.className = [...new Set([...this.className.split(' '), value])].join(' ').trim(); },
    remove: (value: string) => { this.className = this.className.split(' ').filter(item => item !== value).join(' '); },
    contains: (value: string) => this.className.split(' ').includes(value),
    toggle: (value: string, force?: boolean) => {
      const add = force ?? !this.classList.contains(value);
      if (add) this.classList.add(value); else this.classList.remove(value);
      return add;
    }
  };
  setAttribute(name: string, value: string) {
    this.attributes.set(name, value);
    if (name === 'value') this.value = value;
    if (name === 'disabled') this.disabled = true;
    if (name === 'checked') this.checked = true;
  }
  getAttribute(name: string) { return this.attributes.get(name) ?? null; }
  removeAttribute(name: string) { this.attributes.delete(name); if (name === 'disabled') this.disabled = false; }
  addEventListener(name: string, listener: (event: Record<string, unknown>) => unknown) {
    this.listeners.set(name, [...this.listeners.get(name) ?? [], listener]);
  }
  async emit(name: string, extra: Record<string, unknown> = {}) {
    for (const listener of this.listeners.get(name) ?? []) await listener({ target: this, preventDefault() {}, ...extra });
  }
  async click() {
    if (this.disabled) return;
    if (this.tagName === 'a') this.document.downloads.push(this.getAttribute('download') ?? '');
    await this.emit('click');
  }
  focus() { this.document.activeElement = this; }
  matches(selector: string) {
    const notDisabled = selector.includes(':not(:disabled)');
    selector = selector.replace(':not(:disabled)', '');
    if (notDisabled && this.disabled) return false;
    const attribute = selector.match(/^\[([^=\]]+)(?:=["']?([^"'\]]+)["']?)?\]$/);
    if (attribute) return attribute[2] ? this.getAttribute(attribute[1]) === attribute[2] : this.attributes.has(attribute[1]);
    const tagClass = selector.match(/^([a-z0-9]+)\.([\w-]+)$/i);
    if (tagClass) return this.tagName === tagClass[1].toLowerCase() && this.classList.contains(tagClass[2]);
    if (selector.startsWith('.')) return this.classList.contains(selector.slice(1));
    if (selector.startsWith('#')) return this.getAttribute('id') === selector.slice(1);
    return this.tagName === selector.toLowerCase();
  }
  querySelectorAll(selector: string): TestElement[] {
    const descendants = (node: TestNode): TestElement[] => node.children.flatMap(child => child instanceof TestElement ? [child, ...descendants(child)] : descendants(child));
    return descendants(this).filter(element => selector.split(',').some(part => element.matches(part.trim())));
  }
  querySelector(selector: string) { return this.querySelectorAll(selector)[0] ?? null; }
  setCustomValidity() {}
  reportValidity() { return true; }
}
export class TestDocument {
  visibilityState = 'visible';
  activeElement: TestElement | null = null;
  downloads: string[] = [];
  listeners = new Map<string, (() => unknown)[]>();
  body = new TestElement('body', this);
  app = new TestElement('div', this);
  constructor() { this.app.setAttribute('id', 'app'); this.body.append(this.app); }
  get hidden() { return this.visibilityState !== 'visible'; }
  createElement(tag: string) { return new TestElement(tag, this); }
  createElementNS(_namespace: string, tag: string) { return this.createElement(tag); }
  createTextNode(value: string) { return Object.assign(new TestNode(), { text: value }); }
  querySelector(selector: string) { return selector === '#app' ? this.app : this.body.querySelector(selector); }
  addEventListener(name: string, listener: () => unknown) { this.listeners.set(name, [...this.listeners.get(name) ?? [], listener]); }
  async visibility(value: 'visible' | 'hidden') {
    this.visibilityState = value;
    for (const listener of this.listeners.get('visibilitychange') ?? []) await listener();
  }
}

export type AdminReply = { ok: boolean; status: number; json(): Promise<unknown>; text(): Promise<string> };
export type AdminRequest = { method: 'GET' | 'POST'; path: string; body: Record<string, unknown>; signal: AbortSignal };
export type AdminRoute = (request: AdminRequest) => AdminReply | Promise<AdminReply>;
export type AdminBrowserOptions = {
  pageFiles?: string[]; pageScripts?: string[]; pages?: Record<string, unknown>[];
  role?: 'OWNER' | 'VIEWER'; environment?: string; routes?: Record<string, AdminRoute>; signIn?: boolean;
};
export type AdminControls = {
  login(): Promise<void>; logout(): Promise<void>; load(append?: boolean, options?: Record<string, unknown>): Promise<void>;
  navigate(view: string): Promise<void>; refreshData(automatic?: boolean): Promise<void>;
  openMember(member: { id: string }): Promise<void>; render(): void;
};
export type AdminState = { view: string; busy: boolean; error: string; success: string; refreshFailed: boolean };
export type AdminBrowser = {
  document: TestDocument; app: TestElement; global: Record<string, unknown>;
  controls: AdminControls; state(): AdminState;
  requests: AdminRequest[]; requestsTo(path: string): AdminRequest[];
  route(key: string, handler: AdminRoute): void;
  text(): string; query(selector: string): TestElement | null; queryAll(selector: string): TestElement[];
  button(text: string): TestElement; findButton(text: string): TestElement | null;
  navLabels(): string[]; clickNav(label: string): Promise<void>;
};

export const reply = (data: unknown, status = 200): AdminReply =>
  ({ ok: status < 400, status, json: async () => data, text: async () => String(data) });
export const deferred = <T,>() => {
  let resolve!: (value: T) => void; let reject!: (reason: unknown) => void;
  const promise = new Promise<T>((done, fail) => { resolve = done; reject = fail; });
  return { promise, resolve, reject };
};
export const flush = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };
export const fixtureMember = { id: 'fixture-member', email: 'member@example.com', paidPlan: 'BASIC', displayName: 'Fixture member', trial: null };

export async function openAdminBrowser(options: AdminBrowserOptions = {}): Promise<AdminBrowser> {
  const document = new TestDocument();
  const requests: AdminRequest[] = [];
  const stamp = () => new Date().toISOString();
  const routes = new Map<string, AdminRoute>([
    ['session', () => reply({ role: options.role ?? 'OWNER', email: 'owner@example.com', environment: options.environment ?? 'LOCAL' })],
    ['support/pending-count', () => reply({ count: 0, checkedAt: stamp() })],
    ['view', () => reply({ rows: [], total: 0, asOf: stamp(), checkedAt: stamp() })],
    ['member', () => reply({ member: fixtureMember, checkedAt: stamp() })],
    ...Object.entries(options.routes ?? {})
  ]);
  const fetch = vi.fn(async (url: string, init?: { method?: string; body?: string; signal: AbortSignal }) => {
    if (url === '/admin/config') return reply({ previewToken: 'fixture-owner', environment: options.environment ?? 'LOCAL' });
    const path = url.replace('/admin/api/', ''); const method = init?.method === 'POST' ? 'POST' : 'GET';
    const request: AdminRequest = { method, path, body: JSON.parse(init?.body ?? '{}') as Record<string, unknown>, signal: init!.signal };
    requests.push(request);
    const handler = routes.get(`${method} ${path}`) ?? routes.get(path);
    if (!handler) throw new Error(`Unexpected fixture request ${method} ${path}`);
    return handler(request);
  });
  const context: Record<string, unknown> = { document, Node: TestNode, fetch, AbortController, Date, Intl, Blob,
    URL: { createObjectURL: vi.fn(() => 'blob:fixture'), revokeObjectURL: vi.fn() }, crypto: { randomUUID: () => 'fixture-request' },
    setTimeout: globalThis.setTimeout, clearTimeout: globalThis.clearTimeout, setInterval: globalThis.setInterval,
    clearInterval: globalThis.clearInterval, console, window: { confirm: vi.fn(() => true) },
    PostDeeAdminPages: [...options.pages ?? []] };
  createContext(context);
  const web = (name: string) => readFile(new URL(`./web/${name}`, import.meta.url), 'utf8');
  for (const name of options.pageFiles ?? []) runInContext(await web(name), context, { filename: name });
  for (const [index, source] of (options.pageScripts ?? []).entries()) runInContext(source, context, { filename: `page-script-${index}.js` });
  const source = await web('admin.js');
  await (runInContext(`(async () => { ${source}\n globalThis.__adminControls = { login, logout, load, navigate, refreshData, openMember, render,
    state: () => ({ view, busy, error, success, refreshFailed }) }; })()`, context, { filename: 'admin.js' }) as Promise<void>);
  const { state, ...controls } = context.__adminControls as AdminControls & { state(): AdminState };
  const findButton = (text: string) => document.app.querySelectorAll('button').find(item => item.textContent === text) ?? null;
  const navButtons = () => document.app.querySelector('nav')?.querySelectorAll('button') ?? [];
  if (options.signIn ?? true) { await controls.login(); await flush(); }
  return { document, app: document.app, global: context, controls, state, requests,
    requestsTo: path => requests.filter(request => request.path === path),
    route: (key, handler) => { routes.set(key, handler); },
    text: () => document.app.textContent,
    query: selector => document.app.querySelector(selector), queryAll: selector => document.app.querySelectorAll(selector),
    button: text => { const found = findButton(text); if (!found) throw new Error(`Missing button: ${text}`); return found; },
    findButton,
    navLabels: () => navButtons().map(item => item.textContent),
    clickNav: async label => {
      const found = navButtons().find(item => item.textContent === label);
      if (!found) throw new Error(`Missing nav item: ${label}`);
      await found.click(); await flush();
    } };
}
