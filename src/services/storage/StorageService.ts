import { StorageProvider, StorageResult, UploadedFile } from './StorageProvider';
import { LocalStorageProvider } from './LocalStorageProvider';
import { S3StorageProvider } from './S3StorageProvider';
import dotenv from 'dotenv';
import pool from '../../config/db';

dotenv.config();

export class StorageService {
    private readonly localProvider: LocalStorageProvider;
    private readonly s3Provider: S3StorageProvider;
    private readonly primaryProvider: StorageProvider;

    constructor() {
        const providerType = process.env.STORAGE_PROVIDER || 'local';
        this.localProvider = new LocalStorageProvider();
        this.s3Provider = new S3StorageProvider();
        this.primaryProvider = providerType === 's3' || providerType === 'r2'
            ? this.s3Provider
            : this.localProvider;
    }

    async uploadFile(file: UploadedFile, ownerId: number, entityType: string, entityId: string, visibility: 'PUBLIC' | 'PRIVATE'): Promise<StorageResult> {
        let provider = this.primaryProvider;
        let result: StorageResult;
        try {
            result = await provider.upload(file, entityType, entityId);
        } catch (error) {
            if (!entityType.startsWith('kyc_') || provider === this.localProvider) {
                throw error;
            }
            console.error('Primary KYC storage upload failed; retrying on local storage', error);
            provider = this.localProvider;
            result = await provider.upload(file, entityType, entityId);
        }
        
        const query = `
            INSERT INTO storage_files 
            (owner_id, entity_type, entity_id, storage_provider, storage_bucket, storage_key, original_filename, mime_type, file_size, visibility)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `;
        
        await pool.execute(query, [
            ownerId, 
            entityType, 
            entityId, 
            result.storageProvider,
            result.storageBucket || null,
            result.storageKey, 
            file.originalname, 
            file.mimetype, 
            file.size ?? null, 
            visibility
        ] as any);

        // Override URL based on visibility if needed
        result.url = provider.getUrl(result.storageKey, visibility);
        return result;
    }

    async deleteFile(storageKey: string): Promise<boolean> {
        const [rows]: any = await pool.execute(
            'SELECT storage_provider, storage_bucket FROM storage_files WHERE storage_key = ? LIMIT 1',
            [storageKey]
        );
        if (rows.length === 0) return false;

        const provider = rows[0].storage_provider === 's3' || rows[0].storage_provider === 'r2'
            ? this.s3Provider
            : this.localProvider;
        const deleted = await provider.delete(storageKey, rows[0].storage_bucket);
        if (deleted) {
            await pool.execute(`DELETE FROM storage_files WHERE storage_key = ?`, [storageKey]);
        }
        
        return deleted;
    }

    getFileUrl(storageKey: string, visibility: 'PUBLIC' | 'PRIVATE'): string {
        return this.primaryProvider.getUrl(storageKey, visibility);
    }

    async readPrivateFile(storageKey: string, providerName: string, storageBucket?: string | null): Promise<Buffer> {
        const provider = providerName === 's3' || providerName === 'r2'
            ? this.s3Provider
            : providerName === 'local'
                ? this.localProvider
                : null;
        if (!provider) {
            throw new Error(`Unsupported storage provider: ${providerName}`);
        }
        return provider.read(storageKey, storageBucket);
    }
}

export const storageService = new StorageService();
