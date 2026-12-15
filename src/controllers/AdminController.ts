import { Request, Response } from 'express';
import { adminService } from '../services/AdminService';
import { monetizationService } from '../services/MonetizationService';

export class AdminController {
    async login(req: Request, res: Response): Promise<void> {
        try {
            const { username, password } = req.body;
            if (!username || !password) {
                res.status(400).json({ error: 'Username and password are required' });
                return;
            }

            const result = await adminService.authenticate(username, password);
            res.status(200).json(result);
        } catch (error: any) {
            res.status(401).json({ error: error.message || 'Authentication failed' });
        }
    }

    async getStats(req: Request, res: Response): Promise<void> {
        try {
            const stats = await adminService.getStats();
            res.status(200).json(stats);
        } catch (error: any) {
            console.error('Admin stats error:', error);
            res.status(500).json({ error: 'Failed to retrieve stats' });
        }
    }

    async getJobs(req: Request, res: Response): Promise<void> {
        try {
            const { status, search } = req.query;
            const jobs = await adminService.getJobs(status as string, search as string);
            res.status(200).json(jobs);
        } catch (error: any) {
            console.error('Admin job list error:', error);
            res.status(500).json({ error: 'Failed to retrieve jobs' });
        }
    }

    async getTechnicians(req: Request, res: Response): Promise<void> {
        try {
            const { status, search } = req.query;
            const technicians = await adminService.getTechnicians(status as string, search as string);
            res.status(200).json(technicians);
        } catch (error: any) {
            console.error('Admin technician list error:', error);
            res.status(500).json({ error: 'Failed to retrieve technicians' });
        }
    }

    async getKycQueue(_req: Request, res: Response): Promise<void> {
        try {
            res.status(200).json(await adminService.getKycQueue());
        } catch (error) {
            console.error('KYC queue error:', error);
            res.status(500).json({ error: 'Failed to retrieve KYC applications' });
        }
    }

    async getKycDocument(req: Request, res: Response): Promise<void> {
        try {
            const technicianId = Number.parseInt(req.params.id as string, 10);
            if (!Number.isInteger(technicianId) || technicianId < 1) {
                res.status(400).json({ error: 'Invalid worker ID' });
                return;
            }
            const document = await adminService.getKycDocument(technicianId, req.params.docType as string);
            res.setHeader('Cache-Control', 'private, no-store');
            res.setHeader('X-Content-Type-Options', 'nosniff');
            res.setHeader('Content-Type', document.mimeType);
            res.setHeader('Content-Disposition', 'inline');
            res.status(200).send(document.buffer);
        } catch (error: any) {
            const notFound = error.message === 'KYC document not found';
            const unsupported = error.message === 'Unsupported KYC document type';
            const unavailable = error.message === 'KYC document is unavailable from primary storage and its local backup';
            const status = notFound ? 404 : unsupported ? 400 : unavailable ? 503 : 500;
            if (status === 500) console.error('KYC document retrieval error:', error);
            res.status(status).json({ error: notFound || unsupported || unavailable ? error.message : 'Failed to retrieve KYC document' });
        }
    }

    async reviewKyc(req: Request, res: Response): Promise<void> {
        try {
            const technicianId = Number.parseInt(req.params.id as string, 10);
            const { decision, reason } = req.body;
            if (!Number.isInteger(technicianId) || technicianId < 1) {
                res.status(400).json({ error: 'Invalid worker ID' });
                return;
            }
            if (!['approve', 'reject'].includes(decision)) {
                res.status(400).json({ error: 'Decision must be approve or reject' });
                return;
            }
            if (reason !== undefined && (typeof reason !== 'string' || reason.length > 500)) {
                res.status(400).json({ error: 'Rejection reason must be 500 characters or fewer' });
                return;
            }
            const result = await adminService.reviewKyc(technicianId, decision, reason);
            res.status(200).json(result);
        } catch (error: any) {
            const clientErrors = [
                'KYC application is not pending review',
                'Required NIC, selfie, and worker skill details must be submitted',
                'One or more identity documents are unavailable',
                'A rejection reason is required',
                'KYC application has already been reviewed'
            ];
            const isClientError = clientErrors.includes(error.message);
            if (!isClientError) console.error('KYC review error:', error);
            res.status(isClientError ? 400 : 500).json({
                error: isClientError ? error.message : 'Failed to review KYC application'
            });
        }
    }

    async createTechnician(req: Request, res: Response): Promise<void> {
        try {
            const { name, phone, nicNumber, bio, categoryId, latitude, longitude } = req.body;
            if (!name || !phone) {
                res.status(400).json({ error: 'Name and phone are required' });
                return;
            }

            const result = await adminService.createTechnician({
                name,
                phone,
                nicNumber,
                bio,
                categoryId: categoryId ? parseInt(categoryId, 10) : undefined,
                latitude: latitude ? parseFloat(latitude) : undefined,
                longitude: longitude ? parseFloat(longitude) : undefined
            });

            res.status(201).json(result);
        } catch (error: any) {
            console.error('Admin technician creation error:', error);
            res.status(500).json({ error: 'Failed to create technician' });
        }
    }

    async updateTechnicianStatus(req: Request, res: Response): Promise<void> {
        try {
            const id = parseInt(req.params.id as string, 10);
            const { status } = req.body;
            if (!status) {
                res.status(400).json({ error: 'Status is required' });
                return;
            }

            const result = await adminService.updateTechnicianStatus(id, status);
            res.status(200).json(result);
        } catch (error: any) {
            console.error('Admin technician status update error:', error);
            res.status(500).json({ error: 'Failed to update technician status' });
        }
    }

    async getInquiries(req: Request, res: Response): Promise<void> {
        try {
            const inquiries = await adminService.getInquiries();
            res.status(200).json(inquiries);
        } catch (error: any) {
            console.error('Admin inquiry list error:', error);
            res.status(500).json({ error: 'Failed to retrieve inquiries' });
        }
    }

    async updateInquiryStatus(req: Request, res: Response): Promise<void> {
        try {
            const id = parseInt(req.params.id as string, 10);
            const { status } = req.body;
            const result = await adminService.updateInquiryStatus(id, status);
            res.status(200).json(result);
        } catch (error: any) {
            console.error('Admin inquiry status update error:', error);
            res.status(500).json({ error: 'Failed to update inquiry status' });
        }
    }

    async getQuarantinedReviews(req: Request, res: Response): Promise<void> {
        try {
            const reviews = await adminService.getQuarantinedReviews();
            res.status(200).json(reviews);
        } catch (error: any) {
            console.error('Admin quarantined review list error:', error);
            res.status(500).json({ error: 'Failed to retrieve quarantined reviews' });
        }
    }

    async updateReviewStatus(req: Request, res: Response): Promise<void> {
        try {
            const id = parseInt(req.params.id as string, 10);
            const { status } = req.body;
            if (!['PUBLISHED', 'QUARANTINED', 'DISPUTED'].includes(status)) {
                res.status(400).json({ error: 'Invalid review status' });
                return;
            }
            const result = await adminService.updateReviewStatus(id, status);
            res.status(200).json(result);
        } catch (error: any) {
            console.error('Admin review status update error:', error);
            res.status(500).json({ error: 'Failed to update review status' });
        }
    }

    async getMonetizationOverview(_req: Request, res: Response): Promise<void> {
        try {
            res.status(200).json(await monetizationService.getAdminMonetizationOverview());
        } catch (error) {
            console.error('Admin monetization overview error:', error);
            res.status(500).json({ error: 'Failed to load monetization overview' });
        }
    }

    async reviewMonetizationTransaction(req: Request, res: Response): Promise<void> {
        try {
            const txId = parseInt(req.params.id as string, 10);
            const { decision, note } = req.body;
            if (!Number.isInteger(txId) || txId < 1) {
                res.status(400).json({ error: 'Invalid transaction ID' });
                return;
            }
            if (!['approve', 'reject'].includes(decision)) {
                res.status(400).json({ error: 'Decision must be approve or reject' });
                return;
            }
            res.status(200).json(await monetizationService.reviewTransaction(txId, decision, note));
        } catch (error: any) {
            const message = error.message || 'Failed to review transaction';
            const status = message.includes('not found') ? 404 : message.includes('pending') ? 400 : 500;
            res.status(status).json({ error: message });
        }
    }

    async adjustWorkerCredits(req: Request, res: Response): Promise<void> {
        try {
            const technicianId = parseInt(req.params.id as string, 10);
            const creditsDelta = parseInt(String(req.body.creditsDelta), 10);
            const note = typeof req.body.note === 'string' ? req.body.note : '';
            if (!Number.isInteger(technicianId) || technicianId < 1 || !Number.isInteger(creditsDelta) || creditsDelta === 0) {
                res.status(400).json({ error: 'Valid technician ID and non-zero creditsDelta are required' });
                return;
            }
            res.status(200).json(await monetizationService.adjustWorkerCredits(technicianId, creditsDelta, note));
        } catch (error: any) {
            const message = error.message || 'Failed to adjust credits';
            res.status(message.includes('not found') ? 404 : 500).json({ error: message });
        }
    }
}

export const adminController = new AdminController();
