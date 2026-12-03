export interface StorageResult {
    storageKey: string;
    url: string;
    storageProvider: 'local' | 's3';
    storageBucket?: string | null;
}

export interface UploadedFile {
    fieldname?: string;
    originalname: string;
    encoding?: string;
    mimetype: string;
    size?: number;
    buffer: Buffer;
}

export interface StorageProvider {
    upload(file: UploadedFile, entityType: string, entityId: string): Promise<StorageResult>;
    delete(storageKey: string, storageBucket?: string | null): Promise<boolean>;
    read(storageKey: string, storageBucket?: string | null): Promise<Buffer>;
    getUrl(storageKey: string, visibility: 'PUBLIC' | 'PRIVATE'): string;
    exists(storageKey: string): Promise<boolean>;
}
