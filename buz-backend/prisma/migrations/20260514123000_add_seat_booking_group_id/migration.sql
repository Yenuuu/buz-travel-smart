ALTER TABLE "SeatBooking" ADD COLUMN IF NOT EXISTS "bookingGroupId" TEXT;
CREATE INDEX IF NOT EXISTS "SeatBooking_bookingGroupId_idx" ON "SeatBooking"("bookingGroupId");
