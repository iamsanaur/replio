import { Body, Controller, Get, Post, Query, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiQuery, ApiTags } from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator';
import { Roles } from '../../common/decorators/roles.decorator';
import { UserRole } from '../../common/enums/user-role.enum';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { JwtPayload } from '../../common/interfaces/jwt-payload.interface';
import { CreateManualProductDto } from './dto/create-manual-product.dto';
import { BulkSyncOpenFoodFactsDto, ImportOpenFoodFactsDto } from './dto/import-openfoodfacts.dto';
import { ProductsService } from './products.service';

@ApiTags('products')
@Controller('products')
export class ProductsController {
  constructor(private readonly products: ProductsService) {}

  @Get()
  @ApiOperation({ summary: 'List products (paginated)' })
  @ApiQuery({ name: 'skip', required: false })
  @ApiQuery({ name: 'take', required: false })
  @ApiQuery({ name: 'category', required: false })
  @ApiQuery({ name: 'q', required: false, description: 'Filter by name, SKU, brand, or barcode' })
  async list(
    @Query('skip') skip?: string,
    @Query('take') take?: string,
    @Query('category') category?: string,
    @Query('q') q?: string,
  ) {
    return this.products.list({
      skip: skip ? parseInt(skip, 10) : 0,
      take: take ? parseInt(take, 10) : 50,
      category,
      q,
    });
  }

  @Post('manual')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Create a product in the catalogue (manual entry)' })
  async createManual(@Body() dto: CreateManualProductDto) {
    const product = await this.products.createManual(dto);
    return { product };
  }

  @Get('search')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Search products (logs demand intelligence)' })
  @ApiQuery({ name: 'q', required: true })
  @ApiQuery({ name: 'lat', required: false })
  @ApiQuery({ name: 'lng', required: false })
  async search(
    @CurrentUser() user: JwtPayload,
    @Query('q') q: string,
    @Query('lat') lat?: string,
    @Query('lng') lng?: string,
  ) {
    const results = await this.products.searchFullQuery(q);
    await this.products.logSearch(
      user.sub,
      q,
      results[0]?.id ?? null,
      lat ? parseFloat(lat) : undefined,
      lng ? parseFloat(lng) : undefined,
    );
    return { items: results };
  }

  @Get('autocomplete')
  @ApiOperation({ summary: 'Autocomplete for product search' })
  @ApiQuery({ name: 'q', required: true })
  @ApiQuery({ name: 'limit', required: false })
  async autocomplete(@Query('q') q: string, @Query('limit') limit?: string) {
    const items = await this.products.searchAutocomplete(q, limit ? parseInt(limit, 10) : 10);
    return { items };
  }

  @Get('catalog-suggest')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Local catalog + external catalogue suggestions (distributor add-to-stock)',
  })
  @ApiQuery({ name: 'q', required: true })
  @ApiQuery({ name: 'limit', required: false })
  async catalogSuggest(@Query('q') q: string, @Query('limit') limit?: string) {
    const items = await this.products.catalogSuggest(q, limit ? parseInt(limit, 10) : 20);
    return { items };
  }

  @Post('import-openfoodfacts')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.DISTRIBUTOR, UserRole.ADMIN)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Import product details + image from Open Food Facts by barcode' })
  async importOpenFoodFacts(@Body() dto: ImportOpenFoodFactsDto) {
    const product = await this.products.importFromOpenFoodFacts(dto.code);
    return { product };
  }

  @Post('admin/sync-openfoodfacts-india')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles(UserRole.ADMIN)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Bulk import India-tagged products from Open Food Facts (paginated, slow)',
  })
  async bulkSyncIndia(@Body() dto: BulkSyncOpenFoodFactsDto) {
    return this.products.bulkSyncOpenFoodFactsIndia(dto.maxPages ?? 5, dto.pageSize ?? 24);
  }
}
