import {
  BadRequestException,
  Controller,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBearerAuth, ApiBody, ApiConsumes, ApiOperation, ApiTags } from '@nestjs/swagger';
import { diskStorage } from 'multer';
import { extname, join } from 'path';
import { randomUUID } from 'crypto';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { UploadsService } from './uploads.service';

const imageFilter = (
  _req: unknown,
  file: Express.Multer.File,
  cb: (error: Error | null, acceptFile: boolean) => void,
) => {
  if (!/^image\/(jpeg|png|webp)$/.test(file.mimetype)) {
    cb(new BadRequestException('Only JPEG, PNG, or WebP images are allowed'), false);
    return;
  }
  cb(null, true);
};

const uploadsRoot = () => {
  const configured = process.env.UPLOADS_DIR?.trim();
  if (configured && configured.length > 0) return configured;
  return join(process.cwd(), 'uploads');
};

const storage = (sub: 'profile' | 'product') =>
  diskStorage({
    destination: (_req, _file, cb) => {
      cb(null, join(uploadsRoot(), sub));
    },
    filename: (_req, file, cb) => {
      const ext = extname(file.originalname).toLowerCase();
      const safe = ext.match(/^\.(jpe?g|png|webp)$/) ? ext : '.jpg';
      cb(null, `${randomUUID()}${safe}`);
    },
  });

@ApiTags('uploads')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('uploads')
export class UploadsController {
  constructor(private readonly uploads: UploadsService) {}

  @Post('profile')
  @ApiOperation({ summary: 'Upload a profile photo; returns public URL for PATCH /users/me' })
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      properties: { file: { type: 'string', format: 'binary' } },
      required: ['file'],
    },
  })
  @UseInterceptors(
    FileInterceptor('file', {
      storage: storage('profile'),
      limits: { fileSize: 5 * 1024 * 1024 },
      fileFilter: imageFilter,
    }),
  )
  uploadProfile(@UploadedFile() file: Express.Multer.File) {
    if (!file) throw new BadRequestException('file is required');
    return { url: this.uploads.buildFileUrl('profile', file.filename) };
  }

  @Post('product')
  @ApiOperation({ summary: 'Upload a product image; returns public URL for manual product create' })
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      properties: { file: { type: 'string', format: 'binary' } },
      required: ['file'],
    },
  })
  @UseInterceptors(
    FileInterceptor('file', {
      storage: storage('product'),
      limits: { fileSize: 5 * 1024 * 1024 },
      fileFilter: imageFilter,
    }),
  )
  uploadProduct(@UploadedFile() file: Express.Multer.File) {
    if (!file) throw new BadRequestException('file is required');
    return { url: this.uploads.buildFileUrl('product', file.filename) };
  }
}
