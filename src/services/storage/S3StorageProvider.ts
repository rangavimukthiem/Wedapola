import { StorageProvider, StorageResult, UploadedFile } from './StorageProvider';
import { S3Client, PutObjectCommand, DeleteObjectCommand, HeadObjectCommand, GetObjectCommand } from '@aws-sdk/client-s3';
import crypto from 'crypto';
import path from 'path';
import dotenv from 'dotenv';

dotenv.config();

export class S3StorageProvider implements StorageProvider {
    private s3: S3Client;
    private endpoint?: string;
    private providerType: string;
    private bucketName: string;
    private kycBucketName?: string;
    private publicDomain: string;
    private accessKeyId: string;
    private secretAccessKey: string;

    constructor() {
        this.providerType = (process.env.STORAGE_PROVIDER || 'local').trim().toLowerCase();
        const accountId = process.env.R2_ACCOUNT_ID?.trim();
        this.endpoint = this.providerType === 'r2' && accountId
            ? `https://${accountId}.r2.cloudflarestorage.com`
            : process.env.S3_ENDPOINT?.trim().replace(/\/+$/, '') || undefined;
        this.bucketName = process.env.S3_BUCKET_NAME?.trim() || '';
        this.kycBucketName = process.env.S3_KYC_BUCKET_NAME?.trim();
        this.publicDomain = process.env.S3_PUBLIC_DOMAIN?.trim().replace(/\/+$/, '') || '';
        this.accessKeyId = process.env.S3_ACCESS_KEY_ID?.trim() || '';
        this.secretAccessKey = process.env.S3_SECRET_ACCESS_KEY?.trim() || '';
        
        this.s3 = new S3Client({
            region: 'auto', // Cloudflare R2 uses 'auto'
            endpoint: this.endpoint,
            credentials: {
                accessKeyId: this.accessKeyId,
                secretAccessKey: this.secretAccessKey
            }
        });
    }

    assertConfigured(): void {
        if (!this.accessKeyId || !this.secretAccessKey || !this.bucketName || !this.publicDomain) {
            throw new Error('S3-compatible storage requires access keys, S3_BUCKET_NAME, and S3_PUBLIC_DOMAIN');
        }

        if (this.providerType === 'r2') {
            if (!this.endpoint) {
                throw new Error('R2 requires R2_ACCOUNT_ID or S3_ENDPOINT');
            }

            const endpointUrl = new URL(this.endpoint);
            if (
                endpointUrl.protocol !== 'https:' ||
                !/^[a-f0-9]{32}\.r2\.cloudflarestorage\.com$/i.test(endpointUrl.hostname)
            ) {
                throw new Error('R2 S3_ENDPOINT must use https://<account-id>.r2.cloudflarestorage.com');
            }

            const publicUrl = new URL(this.publicDomain);
            if (publicUrl.protocol !== 'https:') {
                throw new Error('S3_PUBLIC_DOMAIN must use HTTPS for R2');
            }
        }
    }

    async upload(file: UploadedFile, entityType: string, entityId: string): Promise<StorageResult> {
        this.assertConfigured();
        const isKyc = entityType.startsWith('kyc_');
        if (isKyc && (!this.kycBucketName || this.kycBucketName === this.bucketName)) {
            throw new Error('S3_KYC_BUCKET_NAME must be a dedicated private bucket for KYC uploads');
        }
        const ext = path.extname(file.originalname);
        const fileName = `${crypto.randomUUID()}${ext}`;
        // e.g. "technicians/123/uuid.jpg"
        const storageKey = `${entityType}/${entityId}/${fileName}`;
        const bucketName = isKyc ? this.kycBucketName! : this.bucketName;

        const command = new PutObjectCommand({
            Bucket: bucketName,
            Key: storageKey,
            Body: file.buffer,
            ContentType: file.mimetype,
        });

        await this.s3.send(command);

        return {
            storageKey,
            url: this.getUrl(storageKey, 'PUBLIC'),
            storageProvider: 's3',
            storageBucket: bucketName
        };
    }

    async delete(storageKey: string, storageBucket?: string | null): Promise<boolean> {
        try {
            const command = new DeleteObjectCommand({
                Bucket: this.bucketForKey(storageKey, storageBucket),
                Key: storageKey,
            });
            await this.s3.send(command);
            return true;
        } catch (error) {
            console.error('Failed to delete S3 object', error);
            return false;
        }
    }

    getUrl(storageKey: string, visibility: 'PUBLIC' | 'PRIVATE'): string {
        if (visibility === 'PRIVATE') {
            // In a real private scenario, we should return a presigned URL or our backend's secure route.
            // For now, we'll point back to our own backend's secure proxy route if we implement one,
            // or generate a presigned URL here (which would require making this function async).
            // Since the interface is synchronous, let's map it to a backend proxy route for now:
            return `${process.env.PUBLIC_STORAGE_BASE_URL || 'http://localhost:3000/storage'}/secure/${storageKey}`;
        }

        if (!this.publicDomain) {
            throw new Error('S3_PUBLIC_DOMAIN must point to the public bucket custom domain');
        }
        return `${this.publicDomain}/${storageKey}`;
    }

    async exists(storageKey: string, storageBucket?: string | null): Promise<boolean> {
        try {
            const command = new HeadObjectCommand({
                Bucket: this.bucketForKey(storageKey, storageBucket),
                Key: storageKey,
            });
            await this.s3.send(command);
            return true;
        } catch (error: any) {
            if (error.name === 'NotFound') {
                return false;
            }
            throw error;
        }
    }

    async read(storageKey: string, storageBucket?: string | null): Promise<Buffer> {
        const response = await this.s3.send(new GetObjectCommand({
            Bucket: this.bucketForKey(storageKey, storageBucket),
            Key: storageKey,
        }));
        if (!response.Body) {
            throw new Error('Stored object has no body');
        }
        return Buffer.from(await response.Body.transformToByteArray());
    }

    private bucketForKey(storageKey: string, storageBucket?: string | null): string {
        if (storageBucket) return storageBucket;
        return storageKey.split('/')[0].startsWith('kyc_')
            ? this.kycBucketName || this.bucketName
            : this.bucketName;
    }
}
