import { Request, Response, NextFunction } from 'express';
import jwt from 'jsonwebtoken';

export interface AuthRequest extends Request {
    user?: {
        userId: number;
        role: string;
        activeRole: 'CUSTOMER' | 'TECHNICIAN';
    };
}

export const authenticateToken = (req: AuthRequest, res: Response, next: NextFunction): void => {
    const authHeader = req.headers['authorization'];
    const token = authHeader && authHeader.split(' ')[1];

    if (!token) {
        res.status(401).json({ error: 'Access token required' });
        return;
    }

    jwt.verify(token, process.env.JWT_SECRET || 'dev_jwt_secret', (err, user) => {
        if (err) {
            res.status(401).json({ error: 'Invalid or expired token' });
            return;
        }
        
        const decoded = user as { userId: number; role: string };
        const appMode = req.header('x-app-mode')?.toLowerCase();
        const activeRole = appMode === 'worker'
            ? 'TECHNICIAN'
            : appMode === 'client'
                ? 'CUSTOMER'
                : decoded.role === 'TECHNICIAN'
                    ? 'TECHNICIAN'
                    : 'CUSTOMER';
        req.user = { ...decoded, activeRole };
        next();
    });
};

export const requireRole = (roles: string[]) => {
    return (req: AuthRequest, res: Response, next: NextFunction): void => {
        const role = req.user?.role;
        const isAdminRoute = roles.includes('ADMIN');
        const isAdmin = role === 'ADMIN';
        const isOrdinaryUser = role === 'USER' || role === 'CUSTOMER' || role === 'TECHNICIAN';
        const allowed = isAdminRoute
            ? isAdmin
            : isOrdinaryUser && roles.some((required) => required === 'CUSTOMER' || required === 'TECHNICIAN');
        if (!allowed) {
            res.status(403).json({ error: 'Insufficient permissions' });
            return;
        }
        next();
    };
};
