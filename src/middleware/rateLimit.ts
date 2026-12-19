import { Request, Response, NextFunction } from 'express';

interface RateLimitEntry {
    count: number;
    resetAt: number;
}

/**
 * Lightweight per-IP rate limiter for public and sensitive endpoints.
 * Keeps memory bounded by pruning expired windows; swap store to Redis for multi-instance scale.
 */
export function createRateLimiter(options: { windowMs: number; maxRequests: number; message?: string }) {
    const store = new Map<string, RateLimitEntry>();
    let lastPrunedAt = Date.now();

    return (req: Request, res: Response, next: NextFunction): void => {
        const now = Date.now();
        if (now - lastPrunedAt > options.windowMs) {
            for (const [key, entry] of store.entries()) {
                if (entry.resetAt <= now) {
                    store.delete(key);
                }
            }
            lastPrunedAt = now;
        }

        const clientIp = (req.ip || req.socket.remoteAddress || 'unknown').trim();
        const existing = store.get(clientIp);
        if (!existing || existing.resetAt <= now) {
            store.set(clientIp, { count: 1, resetAt: now + options.windowMs });
            res.setHeader('X-RateLimit-Limit', String(options.maxRequests));
            res.setHeader('X-RateLimit-Remaining', String(Math.max(0, options.maxRequests - 1)));
            next();
            return;
        }

        existing.count += 1;
        const remaining = Math.max(0, options.maxRequests - existing.count);
        res.setHeader('X-RateLimit-Limit', String(options.maxRequests));
        res.setHeader('X-RateLimit-Remaining', String(remaining));

        if (existing.count > options.maxRequests) {
            res.status(429).json({
                error: options.message || 'Too many requests. Please wait a moment and try again.'
            });
            return;
        }

        next();
    };
}
