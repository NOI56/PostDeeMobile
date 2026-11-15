import { BlockList, isIP } from 'node:net';

import type { Request, RequestHandler } from 'express';

// Records the shape of the proxy chain in front of the API, so the trusted hop
// count can be set from evidence. It logs kinds and positions only, never an
// address or a header value, and stops after a bounded number of requests.

type AddressKind = 'private' | 'public' | 'invalid';
type EdgePosition = number | 'absent' | 'unlisted';

export type ProxyChainShape = {
  forwardedEntries: number;
  fromRight: AddressKind[];
  peer: AddressKind;
  resolved: number;
  edgeClient: { 'cf-connecting-ip': EdgePosition; 'true-client-ip': EdgePosition };
};

export type ProxyChainCheckOptions = {
  log?: (serializedShape: string) => void;
  maxShapes?: number;
  maxSamples?: number;
};

// Counts and positions stop at this many entries, so a long forged header
// cannot produce large numbers or an unbounded search.
const MAX_COUNTED_ENTRIES = 9;
const MAX_KINDS_FROM_RIGHT = 4;

// Loopback, private, link-local and carrier-grade NAT ranges. BlockList also
// matches IPv4 rules for IPv4-mapped IPv6 addresses (::ffff:10.0.0.1).
const privateRanges = new BlockList();
for (const [network, prefix] of [
  ['127.0.0.0', 8], ['10.0.0.0', 8], ['172.16.0.0', 12],
  ['192.168.0.0', 16], ['169.254.0.0', 16], ['100.64.0.0', 10]
] as const) {
  privateRanges.addSubnet(network, prefix, 'ipv4');
}
for (const [network, prefix] of [['::1', 128], ['fc00::', 7], ['fe80::', 10]] as const) {
  privateRanges.addSubnet(network, prefix, 'ipv6');
}

const logShape = (serializedShape: string) => {
  console.info('Proxy chain shape', serializedShape);
};

const classifyAddress = (raw: string | undefined): AddressKind => {
  const address = raw?.trim() ?? '';
  const version = isIP(address);
  if (version === 0) return 'invalid';
  return privateRanges.check(address, version === 4 ? 'ipv4' : 'ipv6') ? 'private' : 'public';
};

const normalizeAddress = (address: string) => {
  const lowered = address.trim().toLowerCase();
  return lowered.startsWith('::ffff:') ? lowered.slice('::ffff:'.length) : lowered;
};

const readSingleHeader = (value: string | string[] | undefined) =>
  Array.isArray(value) ? value[0] : value;

// 1-based position from the right of the nearest entry equal to the address,
// searching only the rightmost entries; 0 when it is not among them.
const positionFromRight = (entries: string[], address: string) => {
  const normalized = normalizeAddress(address);
  const nearestFirst = entries.slice(-MAX_COUNTED_ENTRIES).reverse();
  return nearestFirst.findIndex((entry) => normalizeAddress(entry) === normalized) + 1;
};

const readEdgePosition = (entries: string[], value: string | undefined): EdgePosition => {
  if (value === undefined) return 'absent';
  const position = positionFromRight(entries, value);
  return position === 0 ? 'unlisted' : position;
};

const readShape = (request: Request, forwardedFor: string): ProxyChainShape => {
  const entries = forwardedFor.split(',').map((entry) => entry.trim()).filter(Boolean);
  return {
    forwardedEntries: Math.min(entries.length, MAX_COUNTED_ENTRIES),
    fromRight: entries.slice(-MAX_KINDS_FROM_RIGHT).reverse().map(classifyAddress),
    peer: classifyAddress(request.socket?.remoteAddress),
    resolved: request.ip ? positionFromRight(entries, request.ip) : 0,
    edgeClient: {
      'cf-connecting-ip': readEdgePosition(entries, readSingleHeader(request.headers['cf-connecting-ip'])),
      'true-client-ip': readEdgePosition(entries, readSingleHeader(request.headers['true-client-ip']))
    }
  };
};

export const createProxyChainCheck = ({
  log = logShape,
  maxShapes = 8,
  maxSamples = 500
}: ProxyChainCheckOptions = {}): RequestHandler => {
  const loggedShapes = new Set<string>();
  let samples = 0;

  return (request, _response, next) => {
    try {
      const forwardedFor = readSingleHeader(request.headers['x-forwarded-for']);
      if (forwardedFor !== undefined && samples < maxSamples && loggedShapes.size < maxShapes) {
        samples += 1;
        const serializedShape = JSON.stringify(readShape(request, forwardedFor));
        if (!loggedShapes.has(serializedShape)) {
          loggedShapes.add(serializedShape);
          log(serializedShape);
        }
      }
    } catch {
      // A diagnostic must never break a request.
    }
    next();
  };
};
