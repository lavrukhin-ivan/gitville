-- Customers and accounts. Nothing in the bank API commits: the caller owns the transaction.
create or replace package bank_account_pkg as

  -- Makes a city person a bank customer. Returns the existing customer if already one.
  function open_customer(p_person_id in number) return number;

  -- Customer id of a person, or null if the person is not a customer.
  function find_customer(p_person_id in number) return number;

  function open_account(p_customer_id  in number,
                        p_account_type in varchar2 default 'CURRENT',
                        p_currency     in varchar2 default 'GVD') return number;

  -- Oldest open account of the given type for a person, or null.
  function find_account(p_person_id    in number,
                        p_account_type in varchar2 default 'CURRENT') return number;

  function balance(p_account_id in number) return number;

  procedure freeze_account(p_account_id in number);
  procedure unfreeze_account(p_account_id in number);

  -- Only an empty account can be closed.
  procedure close_account(p_account_id in number);

  -- Id of one of the bank's own accounts: 'GV-CASH', 'GV-FEES', 'GV-INTEREST'.
  function internal_account(p_account_no in varchar2) return number;

end bank_account_pkg;
/
