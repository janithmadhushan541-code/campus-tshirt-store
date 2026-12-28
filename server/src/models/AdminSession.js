import mongoose from 'mongoose';

// Stored in MongoDB so that every server replica accepts the same admin login.
const adminSessionSchema = new mongoose.Schema({
  tokenHash: { type: String, required: true, unique: true },
  // MongoDB deletes expired sessions by itself.
  expiresAt: { type: Date, required: true, expires: 0 }
});

export default mongoose.model('AdminSession', adminSessionSchema);
