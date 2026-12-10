create or replace package body bank_actions_pkg as

  -- The citizen's account of a type, or "not applicable" if there is none.
  function require_account(p_person_id in number, p_type in varchar2 default 'CURRENT') return number is
    l_account_id number := gv_bank.bank_account_pkg.find_account(p_person_id, p_type);
  begin
    if l_account_id is null then
      city_util_pkg.raise_not_applicable('No open ' || p_type || ' account');
    end if;
    return l_account_id;
  end require_account;

  function txn_payload(p_account_id in number, p_amount in number, p_txn_id in number,
                       p_to_account_id in number default null) return varchar2 is
  begin
    return json_object('account_id'    value p_account_id,
                       'to_account_id' value p_to_account_id,
                       'amount'        value p_amount,
                       'txn_id'        value p_txn_id absent on null);
  end txn_payload;

  procedure open_account(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_customer_id number;
    l_account_id  number;
    l_txn_id      number;
  begin
    if gv_bank.bank_account_pkg.find_account(p_person_id, 'CURRENT') is not null then
      city_util_pkg.raise_not_applicable('Already has a current account');
    end if;
    l_customer_id := gv_bank.bank_account_pkg.open_customer(p_person_id);
    l_account_id  := gv_bank.bank_account_pkg.open_account(l_customer_id, 'CURRENT');
    if p_amount > 0 then
      l_txn_id := gv_bank.bank_txn_pkg.deposit(l_account_id, p_amount, 'Opening deposit');
    end if;
    p_details := 'Opened a current account with ' || nvl(p_amount, 0) || ' GVD';
    p_payload := txn_payload(l_account_id, p_amount, l_txn_id);
  end open_account;

  procedure salary(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_account_id number := require_account(p_person_id);
    l_txn_id     number;
  begin
    l_txn_id  := gv_bank.bank_txn_pkg.deposit(l_account_id, p_amount, 'Salary');
    p_details := 'Received salary of ' || p_amount || ' GVD';
    p_payload := txn_payload(l_account_id, p_amount, l_txn_id);
  end salary;

  procedure cash_withdrawal(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_account_id number := require_account(p_person_id);
    l_txn_id     number;
  begin
    l_txn_id  := gv_bank.bank_txn_pkg.withdraw(l_account_id, p_amount, 'ATM withdrawal');
    p_details := 'Withdrew ' || p_amount || ' GVD from an ATM';
    p_payload := txn_payload(l_account_id, p_amount, l_txn_id);
  end cash_withdrawal;

  procedure transfer(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_account_id number := require_account(p_person_id);
    l_other      number;
    l_other_acc  number;
    l_txn_id     number;
  begin
    -- A few tries to find a neighbour who has a bank account.
    for i in 1 .. 5 loop
      l_other     := city_util_pkg.random_person(p_exclude => p_person_id);
      l_other_acc := case when l_other is not null
                          then gv_bank.bank_account_pkg.find_account(l_other, 'CURRENT') end;
      exit when l_other_acc is not null;
    end loop;
    if l_other_acc is null then
      city_util_pkg.raise_not_applicable('Nobody to send money to');
    end if;

    l_txn_id  := gv_bank.bank_txn_pkg.transfer(l_account_id, l_other_acc, p_amount, 'Payment to a neighbour');
    p_details := 'Sent ' || p_amount || ' GVD to ' || city_util_pkg.person_name(l_other);
    p_payload := txn_payload(l_account_id, p_amount, l_txn_id, l_other_acc);
  end transfer;

  procedure open_savings(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_customer_id number := gv_bank.bank_account_pkg.find_customer(p_person_id);
    l_account_id  number;
  begin
    if l_customer_id is null then
      city_util_pkg.raise_not_applicable('Not a bank customer');
    end if;
    if gv_bank.bank_account_pkg.find_account(p_person_id, 'SAVINGS') is not null then
      city_util_pkg.raise_not_applicable('Already has a savings account');
    end if;
    l_account_id := gv_bank.bank_account_pkg.open_account(l_customer_id, 'SAVINGS');
    p_details    := 'Opened a savings account';
    p_payload    := txn_payload(l_account_id, null, null);
  end open_savings;

  procedure save_money(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_current number := require_account(p_person_id, 'CURRENT');
    l_savings number := require_account(p_person_id, 'SAVINGS');
    l_txn_id  number;
  begin
    l_txn_id  := gv_bank.bank_txn_pkg.transfer(l_current, l_savings, p_amount, 'Move to savings');
    p_details := 'Moved ' || p_amount || ' GVD to savings';
    p_payload := txn_payload(l_current, p_amount, l_txn_id, l_savings);
  end save_money;

  procedure savings_interest(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_savings number := require_account(p_person_id, 'SAVINGS');
    l_txn_id  number;
  begin
    if gv_bank.bank_account_pkg.balance(l_savings) = 0 then
      city_util_pkg.raise_not_applicable('Nothing saved yet');
    end if;
    l_txn_id  := gv_bank.bank_txn_pkg.pay_interest(l_savings, p_amount, 'Interest on savings');
    p_details := 'Earned ' || p_amount || ' GVD interest on savings';
    p_payload := txn_payload(l_savings, p_amount, l_txn_id);
  end savings_interest;

  procedure account_fee(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_account_id number := require_account(p_person_id);
    l_txn_id     number;
  begin
    l_txn_id  := gv_bank.bank_txn_pkg.charge_fee(l_account_id, p_amount, 'Account service fee');
    p_details := 'Paid ' || p_amount || ' GVD account fee';
    p_payload := txn_payload(l_account_id, p_amount, l_txn_id);
  end account_fee;

  procedure balance_check(p_person_id in out number, p_amount in number, p_details out varchar2, p_payload out varchar2) is
    l_account_id number := require_account(p_person_id);
    l_balance    number := gv_bank.bank_account_pkg.balance(l_account_id);
  begin
    p_details := 'Checked balance: ' || l_balance || ' GVD';
    p_payload := json_object('account_id' value l_account_id, 'balance' value l_balance);
  end balance_check;

end bank_actions_pkg;
/
