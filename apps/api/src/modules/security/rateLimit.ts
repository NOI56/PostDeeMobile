import type { NextFunction, Request, RequestHandler } from 'express';
import { ipKeyGenerator } from 'express-rate-limit';

import { readAuthUser } from '../auth/authTypes.js';

// What a refusal log line may carry. Never the key, an account id or an
// address: the line only says which limit was reached and how it was keyed.
export type RateLimitEvent = {
  bucket: string;
  keyedBy: 'account' | 'address';
  limit: number;
  windowSeconds: number;
};

export type RateLimitOptions = {
  bucket: string;
  windowMs: number;
  maxRequests: number;
  // Upper bound on remembered clients; the oldest is evicted first.
  maxTrackedClients?: number;
  // Requests for which this returns false pass without counting or headers.
  counts?: (request: Request) => boolean;
  // Called on the first refusal of a key's window only.
  onLimited?: (event: RateLimitEvent) => void;
  now?: () => number;
};

const DEFAULT_MAX_TRACKED_CLIENTS = 10_000;

const logRateLimitEvent = (event: RateLimitEvent) => {
  console.warn('Rate limit trace', JSON.stringify(event));
};

type RateBucket = {
  count: number;
  resetAt: number;
};

// Express resolves req.ip using the configured proxy trust boundary. Reading
// X-Forwarded-For ourselves lets clients prepend an arbitrary bucket key.
const readClientAddress = (request: Request) =>
  ipKeyGenerator(request.ip || request.socket.remoteAddress || 'unknown-client');

const deleteExpiredBuckets = (buckets: Map<string, RateBucket>, now: number) => {
  for (const [key, bucket] of buckets.entries()) {
    if (bucket.resetAt <= now) {
      buckets.delete(key);
    }
  }
};

export const createRateLimitMiddleware = ({
  bucket,
  windowMs,
  maxRequests,
  maxTrackedClients = DEFAULT_MAX_TRACKED_CLIENTS,
  counts,
  onLimited = logRateLimitEvent,
  now = Date.now
}: RateLimitOptions): RequestHandler => {
  const buckets = new Map<string, RateBucket>();
  let nextSweepAt = 0;

  return (request, response, next) => {
    if (counts && !counts(request)) {
      next();
      return;
    }

    const currentTime = now();

    // Sweep at most once per window instead of scanning every bucket on every
    // request; an expired bucket that is still stored is replaced below.
    if (currentTime >= nextSweepAt) {
      deleteExpiredBuckets(buckets, currentTime);
      nextSweepAt = currentTime + windowMs;
    }

    // A signed-in request counts against its account, so customers who share
    // one proxy address do not share a limit. The two prefixes keep account
    // and address keys from ever colliding.
    const authUser = readAuthUser(response.locals);
    const keyedBy: RateLimitEvent['keyedBy'] = authUser ? 'account' : 'address';
    const clientKey = authUser
      ? `${bucket}:account:${authUser.id}`
      : `${bucket}:address:${readClientAddress(request)}`;
    let currentBucket = buckets.get(clientKey);

    if (!currentBucket || currentBucket.resetAt <= currentTime) {
      buckets.delete(clientKey);

      if (buckets.size >= maxTrackedClients) {
        const oldestKey = buckets.keys().next().value;
        if (oldestKey !== undefined) buckets.delete(oldestKey);
      }

      currentBucket = { count: 0, resetAt: currentTime + windowMs };
      buckets.set(clientKey, currentBucket);
    }

    currentBucket.count += 1;

    const remaining = Math.max(maxRequests - currentBucket.count, 0);
    const retryAfterSeconds = Math.max(
      Math.ceil((currentBucket.resetAt - currentTime) / 1000),
      1
    );

    response.setHeader('RateLimit-Limit', String(maxRequests));
    response.setHeader('RateLimit-Remaining', String(remaining));
    response.setHeader('RateLimit-Reset', String(Math.ceil(currentBucket.resetAt / 1000)));

    if (currentBucket.count > maxRequests) {
      // Only the first refusal of a window is reported, so a flood of refused
      // requests cannot flood the log.
      if (currentBucket.count === maxRequests + 1) {
        onLimited({ bucket, keyedBy, limit: maxRequests, windowSeconds: Math.round(windowMs / 1000) });
      }
      response.setHeader('Retry-After', String(retryAfterSeconds));
      response.status(429).json({
        status: 'error',
        code: 'RATE_LIMITED',
        message: 'Too many requests. Please try again shortly.'
      });
      return;
    }

    next();
  };
};

// Runs handlers one after another as one handler. A handler that answers
// without calling next ends the chain. An error passed to next, thrown or
// rejected reaches the outer next exactly once; async handlers (Firebase auth)
// may reject, and nothing else would catch that promise.
export const runInOrder = (...handlers: RequestHandler[]): RequestHandler =>
  (request, response, next: NextFunction) => {
    // Set once control has gone back to the outer next, with or without an error.
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      next();
    };
    // Like Express, an empty rejection still counts as an error.
    const fail = (error: unknown) => {
      if (settled) return;
      settled = true;
      next(error || new Error('Rejected handler'));
    };

    const run = (index: number) => {
      const handler = handlers[index];
      if (!handler) {
        finish();
        return;
      }

      let stepped = false;
      const step = (error?: unknown) => {
        if (stepped || settled) return;
        stepped = true;
        if (error) {
          fail(error);
          return;
        }
        run(index + 1);
      };

      try {
        const result: unknown = handler(request, response, step);
        if (result && typeof (result as PromiseLike<unknown>).then === 'function') {
          // A rejection after the chain has moved on is dropped: the outer
          // next already ran, and calling it twice would run the route twice.
          (result as PromiseLike<unknown>).then(undefined, fail);
        }
      } catch (error) {
        // Once the outer next has run, a synchronous throw came from a later
        // route handler: rethrow it so Express handles it as it would without
        // this wrapper, instead of swallowing it here.
        if (settled) throw error;
        fail(error);
      }
    };

    run(0);
  };
