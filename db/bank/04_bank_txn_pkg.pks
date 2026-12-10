-- Money movements. Each call posts one bank_txn with two balanced ledger entries,
-- or raises and leaves nothing behind. Nothing here commits: the caller owns the transaction.
create or replace package bank_txn_pkg as

  -- Cash in at the counter / ATM. Returns txn_id.
  function deposit(p_account_id  in number,
                   p_amount      in number,
                   p_description in varchar2 default 'Cash deposit') return number;

  -- Cash out. Fails with bank_err.insufficient_funds if the balance is too low.
  function withdraw(p_account_id  in number,
                    p_amount      in number,
                    p_description in varchar2 default 'Cash withdrawal') return number;

  function transfer(p_from_account_id in number,
                    p_to_account_id   in number,
                    p_amount          in number,
                    p_description     in varchar2 default 'Transfer') return number;

  function charge_fee(p_account_id  in number,
                      p_amount      in number,
                      p_description in varchar2 default 'Service fee') return number;

  function pay_interest(p_account_id  in number,
                        p_amount      in number,
                        p_description in varchar2 default 'Interest') return number;

end bank_txn_pkg;
/
