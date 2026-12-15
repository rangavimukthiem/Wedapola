import { Response } from 'express';
import { AuthRequest } from '../middleware/auth';
import { jobService } from '../services/JobService';

export class JobController {
    async createRequest(req: AuthRequest, res: Response): Promise<void> {
        try {
            const customerId = req.user!.userId;
            const data = req.body;

            const latitude = Number(data.latitude);
            const longitude = Number(data.longitude);
            const hasCoordinates =
                (typeof data.latitude === 'number' ||
                    (typeof data.latitude === 'string' && data.latitude.trim() !== '')) &&
                (typeof data.longitude === 'number' ||
                    (typeof data.longitude === 'string' && data.longitude.trim() !== ''));
            if (!Number.isInteger(Number(data.categoryId)) || Number(data.categoryId) < 1 ||
                typeof data.description !== 'string' || !data.description.trim() ||
                !hasCoordinates ||
                !Number.isFinite(latitude) || latitude < -90 || latitude > 90 ||
                !Number.isFinite(longitude) || longitude < -180 || longitude > 180) {
                res.status(400).json({ error: 'A category, description, and valid GPS coordinates are required' });
                return;
            }
            if (typeof data.locationLabel === 'string' && data.locationLabel.trim().length > 255) {
                res.status(400).json({ error: 'Location label must be 255 characters or fewer' });
                return;
            }
            const isDateOnly = (value: unknown): value is string => {
                if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) {
                    return false;
                }
                const parsed = new Date(`${value}T00:00:00.000Z`);
                return Number.isFinite(parsed.getTime()) &&
                    parsed.toISOString().slice(0, 10) === value;
            };
            if (!isDateOnly(data.startDate) || !isDateOnly(data.endDate)) {
                res.status(400).json({ error: 'Valid startDate and endDate (YYYY-MM-DD) are required' });
                return;
            }
            if (data.endDate < data.startDate) {
                res.status(400).json({ error: 'End date cannot be before start date' });
                return;
            }

            const request = await jobService.createRequest(customerId, {
                ...data,
                latitude,
                longitude,
                locationLabel: typeof data.locationLabel === 'string' ? data.locationLabel.trim() : null
            });
            res.status(201).json(request);
        } catch (error: any) {
            if (error.message === 'Job start date cannot be in the past' ||
                error.message === 'Job end date has passed') {
                res.status(400).json({ error: error.message });
                return;
            }
            res.status(500).json({ error: 'Failed to create request' });
        }
    }

    async getRequests(req: AuthRequest, res: Response): Promise<void> {
        try {
            const userId = req.user!.userId;
            const role = req.user!.activeRole;
            let location: { latitude: number; longitude: number; radiusKm: number } | undefined;
            if (role === 'TECHNICIAN') {
                const latitude = Number(req.query.latitude);
                const longitude = Number(req.query.longitude);
                const radiusKm = req.query.radius === undefined ? 50 : Number(req.query.radius);
                if (!Number.isFinite(latitude) || latitude < -90 || latitude > 90 ||
                    !Number.isFinite(longitude) || longitude < -180 || longitude > 180 ||
                    !Number.isFinite(radiusKm) || radiusKm < 1 || radiusKm > 100) {
                    res.status(400).json({ error: 'Valid latitude, longitude, and radius (1-100 km) are required' });
                    return;
                }
                location = { latitude, longitude, radiusKm };
            }
            const requests = await jobService.getRequests(userId, role, location);
            res.status(200).json(requests);
        } catch (error: any) {
            res.status(500).json({ error: 'Failed to fetch requests' });
        }
    }

    async getQuotes(req: AuthRequest, res: Response): Promise<void> {
        const requestId = parseInt(req.params.id as string, 10);
        if (!Number.isInteger(requestId) || requestId < 1) {
            res.status(400).json({ error: 'A valid request ID is required' });
            return;
        }

        try {
            const quotes = await jobService.getQuotes(req.user!.userId, requestId);
            res.status(200).json(quotes);
        } catch (error: any) {
            if (error.message === 'Request not found') {
                res.status(404).json({ error: 'Request not found' });
                return;
            }
            console.error('Failed to fetch request quotes:', error);
            res.status(500).json({ error: 'Failed to fetch quotes' });
        }
    }

    async submitQuote(req: AuthRequest, res: Response): Promise<void> {
        try {
            const technicianId = req.user!.userId;
            const requestId = parseInt(req.params.id as string, 10);
            const data = req.body;

            const laborCost = Number(data.laborCost);
            const materialCost = data.materialCost === undefined ? 0 : Number(data.materialCost);
            if (!Number.isInteger(requestId) || requestId < 1 ||
                !Number.isFinite(laborCost) || laborCost <= 0 || laborCost > 99999999.99 ||
                !Number.isFinite(materialCost) || materialCost < 0 || materialCost > 99999999.99 ||
                laborCost + materialCost > 99999999.99 ||
                (data.description !== undefined &&
                    (typeof data.description !== 'string' || data.description.length > 5000))) {
                res.status(400).json({ error: 'A valid labor price, materials price, and quote message are required' });
                return;
            }
            const quote = await jobService.submitQuote(technicianId, requestId, data);
            res.status(201).json(quote);
        } catch (error: any) {
            const message = error.message || 'Failed to submit quote';
            const status = message.includes('KYC must be approved') ? 403
                : message.includes('Insufficient quote credits') ? 402
                : message === 'Request not found' ? 404
                : message.includes('already submitted') || message.includes('no longer accepting') ? 409
                : 500;
            res.status(status).json({ error: message });
        }
    }

    async acceptQuote(req: AuthRequest, res: Response): Promise<void> {
        try {
            const customerId = req.user!.userId;
            const quoteId = parseInt(req.params.id as string, 10);

            const job = await jobService.acceptQuote(customerId, quoteId);
            res.status(200).json(job);
        } catch (error: any) {
            res.status(500).json({ error: error.message || 'Failed to accept quote' });
        }
    }

    async getJobs(req: AuthRequest, res: Response): Promise<void> {
        try {
            const jobs = await jobService.getJobs(req.user!.userId, req.user!.activeRole);
            res.status(200).json(jobs);
        } catch (error: any) {
            res.status(500).json({ error: error.message || 'Failed to fetch jobs' });
        }
    }

    async updateJobStatus(req: AuthRequest, res: Response): Promise<void> {
        try {
            const jobId = parseInt(req.params.id as string, 10);
            const { status, startPin, notes } = req.body;
            if (!status) {
                res.status(400).json({ error: 'status is required' });
                return;
            }
            const result = await jobService.updateJobStatus(jobId, req.user!.userId, req.user!.activeRole, status, { startPin, notes });
            res.status(200).json(result);
        } catch (error: any) {
            res.status(400).json({ error: error.message || 'Failed to update job status' });
        }
    }

    async uploadJobPhoto(req: AuthRequest, res: Response): Promise<void> {
        try {
            const jobId = parseInt(req.params.id as string, 10);
            const photoType = (req.body.photoType === 'after' ? 'after' : 'before') as 'before' | 'after';
            if (!req.file) {
                res.status(400).json({ error: 'Photo file is required' });
                return;
            }
            const result = await jobService.uploadJobPhoto(jobId, req.user!.userId, photoType, req.file);
            res.status(200).json(result);
        } catch (error: any) {
            res.status(500).json({ error: error.message || 'Failed to upload photo' });
        }
    }

    async submitReview(req: AuthRequest, res: Response): Promise<void> {
        try {
            const jobId = parseInt(req.params.id as string, 10);
            const { rating, behaviorTags, comment } = req.body;
            if (!rating || rating < 1 || rating > 5) {
                res.status(400).json({ error: 'rating between 1 and 5 is required' });
                return;
            }
            const reviewerRole = req.user!.activeRole;
            const result = await jobService.submitReview(jobId, req.user!.userId, reviewerRole, {
                rating: parseInt(rating, 10),
                behaviorTags,
                comment
            });
            res.status(201).json(result);
        } catch (error: any) {
            const message = error.message || 'Failed to submit review';
            const status = message === 'Job not found' ? 404
                : message === 'Unauthorized' ? 403
                : message.includes('already submitted') ? 409
                : message.includes('must be completed') ? 400
                : 500;
            res.status(status).json({ error: message });
        }
    }
}

export const jobController = new JobController();
