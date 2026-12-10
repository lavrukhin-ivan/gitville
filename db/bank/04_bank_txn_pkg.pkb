create or replace package body bank_txn_pkg as

  type t_account is record (
    account_id   account.account_id%type,
    account_no   account.account_no%type,
    account_type account.account_type%type,
    currency     account.currency%type,
    balance      account.balance%type,
    status       account.status%type
  );

  function lock_account(p_account_id in number) return t_account is
    l_acc t_account;
  begin
    select account_id, account_no, account_type, currency, balance, status
      into l_acc
      from account
     where account_id = p_account_id
       for update;
    return l_acc;
  exception
    when no_data_found then
      raise_application_error(bank_err.c_not_found, 'No account with id ' || p_account_id);
  end lock_account;

  procedure add_entry(p_txn_id in number, p_account_id in number, p_amount in number) is
    l_balance_after account.balance%type;
  begin
    update account
       set balance = balance + p_amount
     where account_id = p_account_id
    returning balance into l_balance_after;

    insert into ledger_entry (txn_id, account_id, amount, balance_after)
    values (p_txn_id, p_account_id, p_amount, l_balance_after);
  end add_entry;

  -- The one place money moves: debit one account, credit another.
  function post(p_txn_type    in varchar2,
                p_debit_id    in number,
                p_credit_id   in number,
                p_amount      in number,
                p_description in varchar2) return number is
    l_debit   t_account;
    l_credit  t_account;
    l_txn_id  bank_txn.txn_id%type;
  begin
    if p_amount is null or p_amount <= 0 or p_amount != round(p_amount, 2) then
      raise_application_error(bank_err.c_invalid_amount,
        'Amount must be positive with at most 2 decimals, got ' || nvl(to_char(p_amount), 'null'));
    end if;
    if p_debit_id = p_credit_id then
      raise_application_error(bank_err.c_invalid_state, 'Cannot move money from an account to itself');
    end if;

    -- Lock in a fixed order so two opposite transfers cannot deadlock.
    if p_debit_id < p_credit_id then
      l_debit  := lock_account(p_debit_id);
      l_credit := lock_account(p_credit_id);
    else
      l_credit := lock_account(p_credit_id);
      l_debit  := lock_account(p_debit_id);
    end if;

    if l_debit.status != 'OPEN' then
      raise_application_error(bank_err.c_account_not_open, 'Account ' || l_debit.account_no || ' is ' || l_debit.status);
    end if;
    if l_credit.status != 'OPEN' then
      raise_application_error(bank_err.c_account_not_open, 'Account ' || l_credit.account_no || ' is ' || l_credit.status);
    end if;
    if l_debit.currency != l_credit.currency then
      raise_application_error(bank_err.c_currency_mismatch,
        'Cannot move ' || l_debit.currency || ' to a ' || l_credit.currency || ' account');
    end if;
    if l_debit.account_type != 'INTERNAL' and l_debit.balance < p_amount then
      raise_application_error(bank_err.c_insufficient_funds,
        'Account ' || l_debit.account_no || ' has ' || l_debit.balance || ', needs ' || p_amount);
    end if;

    insert into bank_txn (txn_type, amount, currency, description)
    values (p_txn_type, p_amount, l_debit.currency, substr(p_description, 1, 400))
    returning txn_id into l_txn_id;

    add_entry(l_txn_id, p_debit_id,  -p_amount);
    add_entry(l_txn_id, p_credit_id,  p_amount);
    return l_txn_id;
  end post;

  function deposit(p_account_id  in number,
                   p_amount      in number,
                   p_description in varchar2 default 'Cash deposit') return number is
  begin
    return post('DEPOSIT', bank_account_pkg.internal_account('GV-CASH'), p_account_id, p_amount, p_description);
  end deposit;

  function withdraw(p_account_id  in number,
                    p_amount      in number,
                    p_description in varchar2 default 'Cash withdrawal') return number is
  begin
    return post('WITHDRAWAL', p_account_id, bank_account_pkg.internal_account('GV-CASH'), p_amount, p_description);
  end withdraw;

  function transfer(p_from_account_id in number,
                    p_to_account_id   in number,
                    p_amount          in number,
                    p_description     in varchar2 default 'Transfer') return number is
  begin
    return post('TRANSFER', p_from_account_id, p_to_account_id, p_amount, p_description);
  end transfer;

  function charge_fee(p_account_id  in number,
                      p_amount      in number,
                      p_description in varchar2 default 'Service fee') return number is
  begin
    return post('FEE', p_account_id, bank_account_pkg.internal_account('GV-FEES'), p_amount, p_description);
  end charge_fee;

  function pay_interest(p_account_id  in number,
                        p_amount      in number,
                        p_description in varchar2 default 'Interest') return number is
  begin
    return post('INTEREST', bank_account_pkg.internal_account('GV-INTEREST'), p_account_id, p_amount, p_description);
  end pay_interest;

end bank_txn_pkg;
/
