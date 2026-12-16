from flask import request, Response
from flask_restful import Resource, reqparse
from flask_jwt_extended import jwt_required, get_jwt_identity
from werkzeug.utils import secure_filename
from flaskext.mysql import MySQL
from db import mysql
from db_utils import *
from utils import *
from exceptions_util import *
import os
import datetime
import redis
from config import REDIS_HOST, REDIS_PORT, REDIS_CHARSET

class LoggedAnswer(Resource):
    # Create a logged_answer that stores if the user got the question correct
    @jwt_required
    def post(self):
        data = {}
        data['questionID'] = getParameter("questionID", str, False, "")
        data['termID'] = getParameter("termID", str, True, "")
        data['sessionID'] = getParameter("sessionID", str, True, "")
        data['correct'] = getParameter("correct", str, True, "")
        data['mode'] = getParameter("mode", str, False, "")
 
        permission, user_id = validate_permissions()
        if not permission or not user_id:
            return errorMessage("Invalid user"), 401
        
        try:
            conn = mysql.connect()
            cursor = conn.cursor()

            if data['correct'] == '' or data['correct'].lower() == 'false':
                data['correct'] = '0'
            elif data['correct'].lower() == 'true':
                data['correct'] = '1'

            formatted_time = datetime.datetime.now().time().strftime('%H:%M')

            if data['mode']:
                query = "INSERT INTO `logged_answer` (`questionID`, `termID`, `sessionID`, `correct`, `mode`, `log_time`) \
                    VALUES (%s, %s, %s, %s, %s, %s)"
                postToDB(query, (data['questionID'], data['termID'], data['sessionID'], data['correct'], data['mode'], formatted_time), conn, cursor)
            else:
                query = "INSERT INTO `logged_answer` (`questionID`, `termID`, `sessionID`, `correct`, `log_time`) \
                    VALUES (%s, %s, %s, %s, %s)"
                postToDB(query, (data['questionID'], data['termID'], data['sessionID'], data['correct'], formatted_time), conn, cursor)
            raise ReturnSuccess("Successfully created a logged_answer record", 205)
        except CustomException as error:
            conn.rollback()
            return error.msg, error.returnCode
        except ReturnSuccess as success:
            conn.commit()
            return success.msg, success.returnCode
        except Exception as error:
            conn.rollback()
            return errorMessage(str(error)), 500
        finally:
            if(conn.open):
                cursor.close()
                conn.close()

    # Pull a user's logged_answers based on a given module
    @jwt_required
    def get(self):
        data = {}
        data['moduleID'] = getParameter("moduleID", str, False, "")
        data['userID'] = getParameter("userID", str, False, "")
        data['sessionID'] = getParameter("sessionID", str, False, "")

        permission, user_id = validate_permissions()
        if not permission or not user_id:
            return errorMessage("Invalid user"), 401
        
        try:
            conn = mysql.connect()
            cursor = conn.cursor()

            # Filters are passed as parameters; non-numeric IDs are rejected
            conditions = []
            params = []
            try:
                # (the old "REGEXP '.*'" filters also left out rows where the column was NULL)
                if data['moduleID']:
                    conditions.append("`moduleID` = %s")
                    params.append(int(data['moduleID']))
                else:
                    conditions.append("`moduleID` IS NOT NULL")
                if data['sessionID']:
                    conditions.append("`sessionID` = %s")
                    params.append(int(data['sessionID']))
                # Students can only pull their own records; professors and superusers may pick a user
                if permission == 'pf' or permission == 'su':
                    if data['userID']:
                        conditions.append("`userID` = %s")
                        params.append(int(data['userID']))
                else:
                    conditions.append("`userID` = %s")
                    params.append(int(user_id))
            except (TypeError, ValueError):
                return errorMessage("moduleID, sessionID and userID must be numbers"), 400

            get_questions_query = "SELECT DISTINCT `sessionID` FROM `session`"
            if conditions:
                get_questions_query += " WHERE " + " AND ".join(conditions)
            session_id_list = getFromDB(get_questions_query, tuple(params) if params else None, conn, cursor)

            get_logged_answer_query = "SELECT `logged_answer`.*, `term`.`front`, `deleted_term`.`front` FROM `logged_answer` \
                                    LEFT JOIN `term` ON `term`.`termID` = `logged_answer`.`termID` \
                                    LEFT JOIN `deleted_term` ON `deleted_term`.`termID` = `logged_answer`.`deleted_termID` \
                                    WHERE `sessionID` = %s"
            logged_answers = []

            for sessionID in session_id_list:
                db_results = getFromDB(get_logged_answer_query, sessionID, conn, cursor)
                for result in db_results:
                    if result[9] is None or result[9] == "":
                        front = result[10]
                    else:
                        front = result[9]

                    la_record = {
                        'logID' : result[0],
                        'questionID' : result[1],
                        'termID' : result[2],
                        'sessionID' : result[3],
                        'correct' : result[4],
                        'mode' : result[5],
                        'front' : front
                    }
                    logged_answers.append(la_record)

            if logged_answers:
                raise ReturnSuccess(logged_answers, 200)
            else:
                raise ReturnSuccess("No associated logged answers found for that module and/or user", 200)
        except CustomException as error:
            conn.rollback()
            return error.msg, error.returnCode
        except ReturnSuccess as success:
            conn.commit()
            return success.msg, success.returnCode
        except Exception as error:
            conn.rollback()
            return errorMessage(str(error)), 500
        finally:
            if(conn.open):
                cursor.close()
                conn.close()

class GetLoggedAnswerCSV(Resource):
    @jwt_required
    def get(self):
        permission, user_id = validate_permissions()
        if not permission or not user_id or permission != 'su':
            return errorMessage("Invalid user"), 401
        
        try:
            redis_conn = redis.StrictRedis(host=REDIS_HOST, port=REDIS_PORT, charset=REDIS_CHARSET, decode_responses=True)
        except redis.exceptions.ConnectionError:
            redis_conn = None

        checksum_query = "CHECKSUM TABLE `logged_answer`"
        checksum = getFromDB(checksum_query)
        checksum = str(checksum[0][1])

        if redis_conn is not None:
            logged_ans_chks = redis_conn.get('logged_ans_chks')
        else:
            logged_ans_chks = None

        if checksum == logged_ans_chks:
            csv = redis_conn.get('logged_ans_csv')
        else:
            last_query = "SELECT MAX(logged_answer.logID) FROM `logged_answer`"
            last_db_id = getFromDB(last_query)
            last_db_id = str(last_db_id[0][0])

            if redis_conn is not None:
                last_rd_id = redis_conn.get('last_logged_ans_id')
            else:
                last_rd_id = None

            count_query = "SELECT COUNT(*) FROM `logged_answer`"
            db_count = getFromDB(count_query)
            db_count = str(db_count[0][0])

            if redis_conn is not None:
                rd_log_ans_count = redis_conn.get('log_ans_count')
            else:
                rd_log_ans_count = None

            if db_count != rd_log_ans_count or rd_log_ans_count is None:
                csv = 'Date, Log ID, User ID, Username, Module ID, Deleted Module ID, Module Name, Question ID, Deleted Question ID, Term ID, Deleted Term ID, Session ID, Correct, Log time, Mode\n'
                query = """
                        SELECT `session`.`sessionDate`, `logged_answer`.*, `session`.`userID`, `user`.`username`, `module`.`moduleID`, `module`.`name`, `session`.`deleted_moduleID` FROM `logged_answer` 
                        INNER JOIN `session` ON `session`.`sessionID` = `logged_answer`.`sessionID`
                        INNER JOIN `user` ON `user`.`userID` = `session`.`userID`
                        INNER JOIN `module` on `module`.`moduleID` = `session`.`moduleID`
                        """
                results = getFromDB(query)
                if results and results[0]:
                    for record in results:
                        if record[11] is None:
                            replace_query = "SELECT `name` FROM `deleted_module` WHERE `moduleID` = %s"
                            replace = getFromDB(replace_query, record[13])
                            record[12] = replace[0][0]
                        csv = csv + f"""{record[0]}, {record[9]}, {record[10]}, {record[11]}, {record[13]}, {record[12]}, {record[1]}, {record[7]}, {record[2]}, {record[8]}, {record[3]}, {record[4]}, {str(record[6])}, {record[5]}\n"""
            else:
                csv = ""
                query = "SELECT `session`.`sessionDate`, `logged_answer`.*, `session`.`userID`, `user`.`username`, `module`.`moduleID`, `module`.`name`, `session`.`deleted_moduleID` FROM `logged_answer` \
                        INNER JOIN `session` ON `session`.`sessionID` = `logged_answer`.`sessionID` \
                        INNER JOIN `user` ON `user`.`userID` = `session`.`userID` \
                        INNER JOIN `module` on `module`.`moduleID` = `session`.`moduleID` \
                        WHERE logID > %s"
                results = getFromDB(query, last_db_id)
                if redis_conn.get('logged_ans_csv') is not None:
                    csv = redis_conn.get('logged_ans_csv')

                if results and results[0]:
                    for record in results:
                        if record[11] is None:
                            replace_query = "SELECT `name` FROM `deleted_module` WHERE `moduleID` = %s"
                            replace = getFromDB(replace_query, record[12])
                            record[12] = replace[0][0]
                        csv = csv + f"""{record[0]}, {record[9]}, {record[10]}, {record[11]}, {record[13]}, {record[12]}, {record[1]}, {record[7]}, {record[2]}, {record[8]}, {record[3]}, {record[4]}, {str(record[6])}, {record[5]}\n"""

            last_record_id = results[-1][0]
            
            if redis_conn is not None:
                redis_conn.set('logged_ans_csv', csv)
                redis_conn.set('logged_ans_chks', checksum)
                redis_conn.set('last_logged_ans_id', last_record_id)
                redis_conn.set('log_ans_count', db_count)

        return Response(
            csv,
            mimetype="text/csv",
            headers={"Content-disposition":
            "attachment; filename=Logged_Answers.csv"})