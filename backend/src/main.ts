import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { ConfigService } from '@nestjs/config';
import { ValidationPipe } from '@nestjs/common/pipes/validation.pipe';
import * as express from 'express';
import * as path from 'path';
import * as fs from 'fs';

async function bootstrap() {
  const app = await NestFactory.create(AppModule); 

  const configService = app.get(ConfigService);
  const port = configService.get<number>('PORT') || 3000;

  app.setGlobalPrefix('api');
  app.use(express.json({ limit: '5mb' }));
  app.use(express.urlencoded({ extended: true, limit: '5mb' }));


  //global validation pipe
    app.useGlobalPipes(
    new ValidationPipe({
      whitelist: false,           
      forbidNonWhitelisted: false, 
      transform: true,            
    }),
  );
  app.enableCors({
    origin: true,
    methods: 'GET,HEAD,PUT,PATCH,POST,DELETE,OPTIONS',
    credentials: true,
    allowedHeaders: 'Content-Type, Accept, Authorization',
  });

  // Serve Flutter web build as static files
  const possibleWebPaths = [
    path.join(process.cwd(), 'public'),
    path.join(__dirname, '..', 'public'),
    path.join(__dirname, '..', '..', 'mobile_pos', 'build', 'web'),
  ];
  
  const webBuildPath = possibleWebPaths.find(p => fs.existsSync(p));

  if (webBuildPath) {
    app.use(express.static(webBuildPath));

    // Fallback: serve index.html for any non-API route (SPA routing)
    app.use((req, res, next) => {
      if (!req.path.startsWith('/api')) {
        const indexPath = path.join(webBuildPath, 'index.html');
        if (fs.existsSync(indexPath)) {
          return res.sendFile(indexPath);
        }
      }
      next();
    });
    console.log(`Serving Flutter web from: ${webBuildPath}`);
  } else {
    console.log(`Flutter web build not found (skipping static file serving)`);
  }
  
  await app.listen(port, '0.0.0.0');
  console.log(`Application is running on port: ${port}`);
}
bootstrap();
