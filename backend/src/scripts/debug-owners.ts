import mongoose, { Model, Types } from 'mongoose';
import * as dotenv from 'dotenv';
import { Company, CompanySchema } from '../companies/company.entity';
import { User, UserSchema } from '../users/user.entity';
import { Employee, EmployeeSchema } from '../employees/employee.entity';

dotenv.config();

async function run() {
  const mongoUri = process.env.MONGO_URI;
  if (!mongoUri) {
    console.error('MONGO_URI is not set.');
    return;
  }

  console.log('Connecting to MongoDB...');
  await mongoose.connect(mongoUri);

  try {
    const companyModel = mongoose.model(Company.name, CompanySchema);
    const userModel = mongoose.model(User.name, UserSchema);
    const employeeModel = mongoose.model(Employee.name, EmployeeSchema);

    const companies = await companyModel.find({}).exec();
    console.log('\n=== COMPANIES ===');
    for (const c of companies) {
      console.log(`ID: ${c._id} | Name: ${c.shopName} | OwnerId: ${c.ownerId} | ManagerId: ${c.managerId}`);
    }

    const users = await userModel.find({ role: { $in: ['OWNER', 'MANAGER', 'owner', 'manager'] } }).exec();
    console.log('\n=== USERS (OWNER/MANAGER) ===');
    for (const u of users) {
      console.log(`ID: ${u._id} | Username: ${u.username} | Email: ${u.email} | Role: ${u.role} | CompanyId: ${u.companyId}`);
    }

    const employees = await employeeModel.find({}).exec();
    console.log('\n=== EMPLOYEES ===');
    for (const e of employees) {
      console.log(`ID: ${e._id} | Name: ${e.fullName} | Email: ${e.email} | CompanyId: ${e.companyId} | UserId: ${e.userId}`);
    }

  } catch (error) {
    console.error('Error during debugging:', error);
  } finally {
    await mongoose.connection.close();
    console.log('\nConnection closed.');
  }
}

run();
