import { Response } from 'express';
import { AuthRequest } from '../middleware/auth';
import { monetizationService, PaymentMethod } from '../services/MonetizationService';

const ALLOWED_PAYMENT_METHODS: PaymentMethod[] = ['LANKA_QR', 'CARD', 'BANK_TRANSFER'];

export class MonetizationController {
    async getPlans(_req: AuthRequest, res: Response): Promise<void> {
        try {
            const plans = await monetizationService.getPlans();
            res.status(200).json(plans);
        } catch (error) {
            console.error('Failed to fetch monetization plans:', error);
            res.status(500).json({ error: 'Failed to load monetization plans' });
        }
    }

    async getWallet(req: AuthRequest, res: Response): Promise<void> {
        try {
            const wallet = await monetizationService.getWorkerWallet(req.user!.userId);
            res.status(200).json(wallet);
        } catch (error: any) {
            if (error.message === 'Technician profile not found') {
                res.status(404).json({ error: error.message });
                return;
            }
            console.error('Failed to fetch worker wallet:', error);
            res.status(500).json({ error: 'Failed to load worker billing wallet' });
        }
    }

    async purchasePlan(req: AuthRequest, res: Response): Promise<void> {
        try {
            const { planCode, paymentMethod = 'LANKA_QR', paymentReference } = req.body;
            if (typeof planCode !== 'string' || !planCode.trim()) {
                res.status(400).json({ error: 'planCode is required' });
                return;
            }
            if (!ALLOWED_PAYMENT_METHODS.includes(paymentMethod)) {
                res.status(400).json({
                    error: `paymentMethod must be one of: ${ALLOWED_PAYMENT_METHODS.join(', ')}`
                });
                return;
            }
            if (paymentReference !== undefined && (typeof paymentReference !== 'string' || paymentReference.length > 120)) {
                res.status(400).json({ error: 'paymentReference must be 120 characters or fewer' });
                return;
            }

            const result = await monetizationService.purchasePlan(
                req.user!.userId,
                planCode.trim(),
                paymentMethod,
                paymentReference
            );
            res.status(201).json(result);
        } catch (error: any) {
            const message = error.message || 'Failed to purchase plan';
            const status = message.includes('KYC') ? 403
                : message.includes('not found') ? 404
                : message.includes('required') ? 400
                : 500;
            res.status(status).json({ error: message });
        }
    }
}

export const monetizationController = new MonetizationController();
