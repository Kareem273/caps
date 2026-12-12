import { Dialog, DialogContent, DialogTrigger } from './ui/dialog';
import { DetailsModalBody, type ModalReservationRow } from './details-modal-body';

interface ChartModalWrapperProps {
  children: React.ReactNode;
  title: string;
  reservations: ModalReservationRow[];
}

export function ChartModalWrapper({ children, title, reservations }: ChartModalWrapperProps) {
  return (
    <Dialog>
      <DialogTrigger asChild>
        <div className="cursor-pointer group relative">
          <div className="absolute inset-0 bg-transparent z-10" />
          {children}
        </div>
      </DialogTrigger>
      <DialogContent className="max-w-4xl max-h-[84vh] overflow-hidden flex flex-col z-50">
        <DetailsModalBody title={title} reservations={reservations} />
      </DialogContent>
    </Dialog>
  );
}
